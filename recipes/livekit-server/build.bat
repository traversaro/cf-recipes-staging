@echo on

go-licenses save ./cmd/server --save_path library_licenses
if errorlevel 1 exit /b 1

go build -v -trimpath -ldflags "-s -w" -o "%LIBRARY_BIN%\livekit-server.exe" ./cmd/server
if errorlevel 1 exit /b 1

:: -short skips the integration tests, that need Redis
go test -short -count=1 -timeout=20m ./pkg/rtc/... ./pkg/routing/... ./pkg/sfu/... ./pkg/agent/... ./pkg/config/... ./pkg/utils/...
if errorlevel 1 exit /b 1
:: this package also has tests that start containers, there is no Docker here
go test -short -count=1 -timeout=20m ./pkg/service/... -docker=false
if errorlevel 1 exit /b 1
