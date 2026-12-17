"""Python SDK: a call between two clients, until 10 video frames have arrived."""

import asyncio, os
from livekit import rtc

async def main():
    url = os.environ["LIVEKIT_URL"]
    a, b = rtc.Room(), rtc.Room()
    got = asyncio.get_running_loop().create_future()
    @b.on("track_subscribed")
    def sub(track, *_):
        async def read():
            n = 0
            stream = rtc.VideoStream(track) if track.kind == rtc.TrackKind.KIND_VIDEO else rtc.AudioStream(track)
            async for f in stream:
                n += 1
                if n == 10 and not got.done() and track.kind == rtc.TrackKind.KIND_VIDEO: got.set_result(n)
        tasks.append(asyncio.ensure_future(read()))
    tasks = []
    await a.connect(url, os.environ["LIVEKIT_TOKEN_A"]); await b.connect(url, os.environ["LIVEKIT_TOKEN_B"])
    video, audio = rtc.VideoSource(320, 240), rtc.AudioSource(48000, 1)
    await a.local_participant.publish_track(rtc.LocalVideoTrack.create_video_track("v", video), rtc.TrackPublishOptions())
    await a.local_participant.publish_track(rtc.LocalAudioTrack.create_audio_track("a", audio), rtc.TrackPublishOptions())
    async def send():
        while True:
            video.capture_frame(rtc.VideoFrame(320, 240, rtc.VideoBufferType.RGBA, bytes(320*240*4)))
            await audio.capture_frame(rtc.AudioFrame(bytes(960), 48000, 1, 480)); await asyncio.sleep(0.03)
    tasks.append(asyncio.ensure_future(send()))
    await asyncio.wait_for(got, 60)
    for t in tasks: t.cancel()
    await a.disconnect(); await b.disconnect()

def py_side():
    asyncio.run(main())
    print("Python side ok", flush=True)
