@echo on

go-licenses save ./cmd/server --save_path library_licenses
if errorlevel 1 exit /b 1

go build -v -trimpath -ldflags "-s -w" -o "%LIBRARY_BIN%\livekit-server.exe" ./cmd/server
if errorlevel 1 exit /b 1

:: -short skips the integration tests, that need Redis. Tests skipped by name:
:: * in TestTURN*/TestLoadTURN* the server wants secret files that are private to the
::   user, and looks at the Unix mode: never the case on Windows
:: * the others expect two readings of the clock to differ, the resolution on Windows
::   is too low for that
:: * the last two fail now and then on all platforms, see build.sh
set "SKIP=TestLoadTURNSecrets|TestTURNCredentialsFile|TestBufferFECRecoversDroppedPacket|TestBufferBaseFECRecovery|TestDownTrackFlexFECOnWire|TestEncoderGroupBoundaries/stale|Test_RTPStatsReceiver_UpdateFEC|TestAgent/an_attempt_follows_the_one|TestFirstAnswerMissedDuringICERestart|TestForwardSampleBuffer_Concurrent"
go test -short -count=1 -timeout=20m -skip "%SKIP%" ./pkg/rtc/... ./pkg/routing/... ./pkg/sfu/... ./pkg/agent/... ./pkg/config/... ./pkg/utils/... ./pkg/telemetry/...
if errorlevel 1 exit /b 1
:: this package also has tests that start containers, there is no Docker here. The skipped
:: test expects an error code that Windows does not use (WSAEACCES instead of EACCES).
go test -short -count=1 -timeout=20m -skip "TestNoBroadcastRelayAddressGenerator" ./pkg/service/... -docker=false
if errorlevel 1 exit /b 1
