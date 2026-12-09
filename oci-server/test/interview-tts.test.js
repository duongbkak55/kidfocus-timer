const assert = require("node:assert/strict");
const test = require("node:test");
const { interviewTts } = require("../interview-tts");
const questions = require("../../shared/learning/www/interview-questions.json");

function invoke(handler, body, token) {
  const req = { body, get: (name) => name === "X-Firebase-AppCheck" ? token : undefined };
  const res = {
    code: 200,
    status(code) { this.code = code; return this; },
    type(type) { this.contentType = type; return this; },
    set(name, value) { this[name] = value; return this; },
    send(data) { this.data = data; return this; },
    json(data) { return this.send(data); },
  };
  return Promise.resolve(handler(req, res)).then(() => res);
}

test("built-in interview uses the configured sample voices and caches repeats", async () => {
  const synthCalls = [];
  const handler = interviewTts(questions, {
    verifyAppCheck: () => assert.fail("built-in audio needs no account"),
    synthesize: async (input) => {
      synthCalls.push(input);
      return Buffer.from("mp3");
    },
  });
  for (const locale of ["vi", "en"]) {
    const body = { questionId: "interview-001", locale, kind: "answer" };
    const result = await invoke(handler, body);
    assert.equal(result.code, 200);
    assert.equal(result.contentType, "audio/mpeg");
    assert.equal(result.data.toString(), "mp3");
    await invoke(handler, body);
  }
  assert.deepEqual(synthCalls, [
    { text: questions[0].vi.answer, voice: "vi-VN-HoaiMyNeural", pitch: "+16Hz" },
    { text: questions[0].en.answer, voice: "en-US-AnaNeural", pitch: "+0Hz" },
  ]);
});

test("custom scripts require App Check and are never cached", async () => {
  let synthCalls = 0;
  const handler = interviewTts(questions, {
    verifyAppCheck: async (token) => assert.equal(token, "valid"),
    synthesize: async () => {
      synthCalls++;
      return Buffer.from("mp3");
    },
  });
  const body = { text: "What is your favorite sport?", locale: "en", kind: "question" };
  assert.equal((await invoke(handler, body)).code, 401);
  assert.equal((await invoke(handler, body, "bad")).code, 401);
  assert.equal(synthCalls, 0);
  for (let i = 0; i < 2; i++) {
    const result = await invoke(handler, body, "valid");
    assert.equal(result.code, 200);
    assert.equal(result["Cache-Control"], "no-store");
  }
  assert.equal(synthCalls, 2);
});

test("invalid requests stay within the built-in bank and custom input limit", async () => {
  const handler = interviewTts(questions, {
    verifyAppCheck: () => assert.fail("invalid requests need no verification"),
    synthesize: () => assert.fail("invalid requests must never be synthesized"),
  });
  const reference = { locale: "vi", kind: "answer", questionId: "interview-001" };
  assert.equal((await invoke(handler, { ...reference, locale: "fr" })).code, 400);
  assert.equal((await invoke(handler, { ...reference, kind: "constructor" })).code, 400);
  assert.equal((await invoke(handler, { ...reference, questionId: "missing" })).code, 404);
  assert.equal((await invoke(handler, { ...reference, text: "override" })).code, 400);
  assert.equal((await invoke(handler, { locale: "vi", kind: "answer", text: "x".repeat(1001) })).code, 400);
});

test("concurrent cache misses share a job and recover after synthesis fails", async () => {
  let release;
  const handler = interviewTts(questions, {
    verifyAppCheck: () => {},
    synthesize: () => new Promise((resolve, reject) => { release = { resolve, reject }; }),
  });
  const body = { locale: "vi", kind: "question", questionId: "interview-001" };
  const first = invoke(handler, body);
  const same = invoke(handler, body);
  assert.equal((await invoke(handler, { ...body, locale: "en" })).code, 503);
  release.reject(new Error("provider offline"));
  assert.equal((await first).code, 503);
  assert.equal((await same).code, 503);
  const retry = invoke(handler, body);
  await Promise.resolve();
  release.resolve(Buffer.from("mp3"));
  assert.equal((await retry).code, 200);
});
