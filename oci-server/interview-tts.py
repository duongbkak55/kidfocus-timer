"""Generate MP3 speech using the same Edge TTS provider as EnglishCity."""

import asyncio
import json
import sys

import edge_tts


async def main():
    request = json.load(sys.stdin)
    speech = edge_tts.Communicate(
        request["text"], request["voice"], rate="-10%", pitch=request["pitch"]
    )
    async for chunk in speech.stream():
        if chunk["type"] == "audio":
            sys.stdout.buffer.write(chunk["data"])


if __name__ == "__main__":
    asyncio.run(main())
