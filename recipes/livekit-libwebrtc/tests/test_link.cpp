// Use the library like webrtc-sys does: create a factory and a peer connection
#include <iostream>

#include "api/create_modular_peer_connection_factory.h"
#include "api/peer_connection_interface.h"
#include "rtc_base/ssl_adapter.h"
#include "rtc_base/thread.h"

class Observer : public webrtc::PeerConnectionObserver {
  void OnSignalingChange(webrtc::PeerConnectionInterface::SignalingState) override {}
  void OnDataChannel(webrtc::scoped_refptr<webrtc::DataChannelInterface>) override {}
  void OnIceGatheringChange(webrtc::PeerConnectionInterface::IceGatheringState) override {}
  void OnIceCandidate(const webrtc::IceCandidate*) override {}
};

int main() {
  webrtc::InitializeSSL();
  auto network = webrtc::Thread::CreateWithSocketServer();
  auto worker = webrtc::Thread::Create();
  auto signaling = webrtc::Thread::Create();
  network->Start();
  worker->Start();
  signaling->Start();

  webrtc::PeerConnectionFactoryDependencies deps;
  deps.network_thread = network.get();
  deps.worker_thread = worker.get();
  deps.signaling_thread = signaling.get();
  auto factory = webrtc::CreateModularPeerConnectionFactory(std::move(deps));
  if (!factory) return 1;

  Observer observer;
  webrtc::PeerConnectionInterface::RTCConfiguration config;
  config.sdp_semantics = webrtc::SdpSemantics::kUnifiedPlan;
  auto pc = factory->CreatePeerConnectionOrError(
      config, webrtc::PeerConnectionDependencies(&observer));
  if (!pc.ok()) {
    std::cerr << pc.error().message() << "\n";
    return 1;
  }
  // BoringSSL generates a certificate here
  auto channel = pc.value()->CreateDataChannelOrError("test", nullptr);
  if (!channel.ok()) return 1;
  pc.value()->Close();
  std::cout << "OK\n";
}
