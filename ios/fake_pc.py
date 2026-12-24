"""Stand-in for the PC server in the simulator test: speaks the /ws protocol and reads "open instagram", then
"what is the weather today" on the next connection."""
import asyncio
import json

from websockets.asyncio.server import serve


def words(text):
    return [{"text": w, "confidence": 0.9} for w in text.split()]


said = ["open instagram", "what is the weather today"]


async def talk(ws):
    text = said.pop(0)
    said.append(text)
    async for raw in ws:
        kind = json.loads(raw)["type"]
        print(kind, len(raw), flush=True)
        if kind == "chunk":  # an unfinished phrase, so the app has to wait for the full reading
            await ws.send(json.dumps({"type": "stream", "committed": words(text[:4]), "tentative": words("...")}))
        elif kind == "end":
            await ws.send(json.dumps({"type": "raw", "words": words(text)}))


async def main():
    async with serve(talk, "127.0.0.1", 8123, max_size=None):
        await asyncio.Future()


asyncio.run(main())
