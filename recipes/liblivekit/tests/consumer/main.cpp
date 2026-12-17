// Start the SDK, and create a track: this also needs liblivekit_ffi and WebRTC
#include <livekit/livekit.h>

#include <iostream>
#include <memory>

int main() {
  if (!livekit::initialize()) return 1;
  {
    auto source = std::make_shared<livekit::AudioSource>(48000, 1);
    auto track = livekit::LocalAudioTrack::createLocalAudioTrack("test", source);
    if (!track) return 1;
  }
  livekit::shutdown();
  std::cout << "created a track" << std::endl;
  return 0;
}
