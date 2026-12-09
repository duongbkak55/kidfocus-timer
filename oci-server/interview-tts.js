const { spawn } = require("node:child_process");
const path = require("node:path");

const MAX_AUDIO_BYTES = 512 * 1024;
const CHILD_TEXT_LIMIT = 1_000;
const CACHE_SIZE = 32;

const voices = {
  vi: {
    question: { voice: "vi-VN-NamMinhNeural", pitch: "+0Hz" },
    answer: { voice: "vi-VN-HoaiMyNeural", pitch: "+16Hz" },
  },
  en: {
    question: { voice: "en-US-JennyNeural", pitch: "+0Hz" },
    answer: { voice: "en-US-AnaNeural", pitch: "+0Hz" },
  },
};

function generateAudio({ text, voice, pitch }, python = process.env.TTS_PYTHON || "python3") {
  return new Promise((resolve, reject) => {
    const worker = spawn(python, [path.join(__dirname, "interview-tts.py")], {
      stdio: ["pipe", "pipe", "ignore"],
      timeout: 22_000,
      killSignal: "SIGKILL",
    });
    const chunks = [];
    let bytes = 0;
    worker.stdout.on("data", (chunk) => {
      bytes += chunk.length;
      if (bytes > MAX_AUDIO_BYTES) {
        worker.kill("SIGKILL");
      } else {
        chunks.push(chunk);
      }
    });
    worker.once("error", reject);
    worker.once("close", (code) => {
      if (code === 0 && bytes > 0 && bytes <= MAX_AUDIO_BYTES) resolve(Buffer.concat(chunks, bytes));
      else reject(new Error("TTS_UNAVAILABLE"));
    });
    worker.stdin.on("error", reject);
    worker.stdin.end(JSON.stringify({ text, voice, pitch }));
  });
}

function interviewTts(questions, { verifyAppCheck, synthesize = generateAudio }) {
  const bank = new Map(questions.map((question) => [question.id, question]));
  const cache = new Map();
  const pending = new Map();
  let active = 0;

  return async (req, res) => {
    const { questionId, locale, kind, text } = req.body ?? {};
    const voice = typeof locale === "string" && typeof kind === "string" &&
      Object.hasOwn(voices, locale) && Object.hasOwn(voices[locale], kind)
      ? voices[locale][kind] : null;
    const builtIn = typeof questionId === "string" && text === undefined;
    const custom = questionId === undefined && typeof text === "string" &&
      text.length <= CHILD_TEXT_LIMIT && text.trim().length > 0;
    if (!voice || (!builtIn && !custom)) {
      return res.status(400).json({ error: "INVALID_TTS_REQUEST" });
    }

    let spokenText;
    let key;
    if (builtIn) {
      spokenText = bank.get(questionId)?.[locale]?.[kind];
      if (!spokenText) return res.status(404).json({ error: "QUESTION_NOT_FOUND" });
      key = `${questionId}:${locale}:${kind}`;
    } else {
      try {
        const token = req.get("X-Firebase-AppCheck");
        if (!token) return res.status(401).json({ error: "APP_CHECK_REQUIRED" });
        await verifyAppCheck(token);
      } catch {
        return res.status(401).json({ error: "APP_CHECK_REQUIRED" });
      }
      spokenText = text.trim();
    }

    let work = key && pending.get(key);
    try {
      let audio = key && cache.get(key);
      if (!audio) {
        if (!work) {
          if (active >= 1) return res.status(503).json({ error: "TTS_BUSY" });
          active++;
          work = Promise.resolve().then(() => synthesize({ text: spokenText, ...voice }))
            .then((result) => {
              if (key) {
                cache.set(key, result);
                if (cache.size > CACHE_SIZE) cache.delete(cache.keys().next().value);
              }
              return result;
            })
            .finally(() => {
              active--;
              if (key) pending.delete(key);
            });
          if (key) pending.set(key, work);
        }
        audio = await work;
      }
      return res.set("Cache-Control", "no-store").type("audio/mpeg").send(audio);
    } catch {
      return res.status(503).json({ error: "TTS_UNAVAILABLE" });
    }
  };
}

module.exports = { generateAudio, interviewTts };
