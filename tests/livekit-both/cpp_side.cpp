// C++ SDK: connect to the server, and publish an audio track
#include <livekit/livekit.h>

#include <cstdlib>
#include <iostream>
#include <memory>
extern "C" int cpp_side() {
  livekit::initialize();
  {
    auto source = std::make_shared<livekit::AudioSource>(48000, 1);
    auto track = livekit::LocalAudioTrack::createLocalAudioTrack("test", source);
    if (!track) return 1;
    livekit::Room room;
    if (!room.connect(std::getenv("LIVEKIT_URL"), std::getenv("LIVEKIT_TOKEN_A"), {})) return 2;
    room.localParticipant().lock()->publishTrack(track, {});
    if (!room.disconnect()) return 3;
  }
  std::cout << "C++ side ok" << std::endl;
  return 0;
}
