FLUTTER ?= $(shell if command -v flutter >/dev/null 2>&1; then command -v flutter; else echo $(HOME)/.local/share/flutter/bin/flutter; fi)
CHROME_EXECUTABLE ?= $(shell if [ -x /usr/bin/google-chrome-stable ]; then echo /usr/bin/google-chrome-stable; fi)
PORT ?= 8080
DOCKER ?= docker
RELEASE_DIR ?= build/release
BUILD_NUMBER ?= 1
ANDROID_HOME ?= $(HOME)/Android/Sdk
export ANDROID_HOME
INSTANCE_URL ?= $(shell \
	sed -nE 's/^[[:blank:]]*(export[[:blank:]]+)?INSTANCE_URL[[:blank:]]*=[[:blank:]]*(.*)/\2/p' .env 2>/dev/null \
	| tail -n 1 \
	| sed -E -e 's/[[:space:]]+$$//' -e "s/^(['\"])(.*)\\1$$/\\2/")
export INSTANCE_URL

HOST_OS := $(shell uname -s)
DEFINES = $(if $(strip $(INSTANCE_URL)),--dart-define="INSTANCE_URL=$$INSTANCE_URL")

ifeq ($(HOST_OS),Linux)
NATIVE_TARGETS := build-android build-aab build-linux
else ifeq ($(HOST_OS),Darwin)
NATIVE_TARGETS := build-android build-aab build-macos build-ios
else
NATIVE_TARGETS := build-android build-aab build-windows
endif

.PHONY: help install run-dev run-build run-preview clean test analyze \
	build-web build-android build-apk-split build-aab build-linux build-macos build-windows build-ios build-all

.PHONY: docker-build-web docker-build-linux docker-build-android docker-build-aab docker-build-all

define PREVIEW_PY
import http.server, io, json, os, re
from urllib.parse import parse_qs, urlsplit
root = os.path.join("build", "web")
class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".md": "text/plain; charset=utf-8",
    }

    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=root, **kwargs)

    def send_head(self):
        url = urlsplit(self.path)
        instance = os.environ.get("INSTANCE_URL", "").strip()
        if url.path == "/instance-config.json":
            data = json.dumps({"instanceUrl": instance} if instance else {}).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            return io.BytesIO(data)
        query = parse_qs(url.query)
        source_format = query.get("raw", query.get("download", [""]))[0]
        if url.path == "/library/docs" and source_format == "md":
            doc = query.get("doc", [""])[0]
            if not re.fullmatch(r"[A-Za-z0-9_-]+(?:/[A-Za-z0-9_-]+)*", doc):
                self.send_error(404)
                return None
            lang = "en" if query.get("lang", [""])[0].lower() == "en" else "ru"
            self.path = f"/assets/docs/{lang}/{doc}.md"
            if lang == "en" and not os.path.isfile(self.translate_path(self.path)):
                self.path = f"/assets/docs/ru/{doc}.md"
        elif not os.path.exists(self.translate_path(url.path)):
            self.path = "/index.html"
        return super().send_head()
http.server.ThreadingHTTPServer(("127.0.0.1", int(os.environ["PORT"])), Handler).serve_forever()
endef
export PREVIEW_PY

help:
	@echo "Pepeunit client - Commands:"
	@echo ""
	@echo "install:          Install client dependencies"
	@echo "run-dev:          Run the client in Chrome"
	@echo "run-build:        Build the web client"
	@echo "run-preview:      Serve the web build on http://127.0.0.1:$(PORT)"
	@echo "clean:            Remove the Flutter build"
	@echo "test:             Run the tests (one file or more: make test T=test/network_test.dart)"
	@echo "analyze:          Run the static analysis"
	@echo ""
	@echo "Builds (artifacts are listed after each build):"
	@echo "build-web:        Web           -> build/web"
	@echo "build-android:    Android APK   -> build/app/outputs/flutter-apk/app-release.apk"
	@echo "build-apk-split:  Android APK per ABI (smaller files)"
	@echo "build-aab:        Android AAB for Google Play"
	@echo "build-linux:      Linux bundle  (Linux host only)"
	@echo "build-macos:      macOS app     (macOS host only)"
	@echo "build-ios:        iOS app, no codesign (macOS host only)"
	@echo "build-windows:    Windows exe   (Windows host only)"
	@echo "build-all:        web + every target this host ($(HOST_OS)) can build"
	@echo ""
	@echo "Development, preview and native builds accept optional INSTANCE_URL from .env, the environment or the command line."
	@echo "Pass optional runtime settings to the web image with docker run --env-file .env."
	@echo ""
	@echo "Container builds (Docker on AMD64):"
	@echo "docker-build-web:      Web files -> build/web"
	@echo "docker-build-linux:    Linux AMD64 archive -> $(RELEASE_DIR)"
	@echo "docker-build-android:  Android ARM64 APK -> $(RELEASE_DIR)"
	@echo "docker-build-aab:      Android AAB -> $(RELEASE_DIR)"
	@echo "docker-build-all:      All container builds above"

install:
	@echo "Install client dependencies"
	$(FLUTTER) pub get

run-dev:
	@echo "Run the client in Chrome"
	@set --; if [ -f .temp/run-dev.args ]; then \
		while IFS= read -r arg; do set -- "$$@" "$$arg"; done < .temp/run-dev.args; \
	fi; CHROME_EXECUTABLE="$(CHROME_EXECUTABLE)" exec $(FLUTTER) run -d chrome $(DEFINES) "$$@"

run-build:
	@echo "Build the web client"
	$(FLUTTER) build web --release --base-href /

run-preview:
	@echo "Serve the web build on http://127.0.0.1:$(PORT)"
	@test -d build/web || { echo "Run make run-build first"; exit 1; }
	PORT=$(PORT) python3 -c "$$PREVIEW_PY"

clean:
	@echo "Remove the Flutter build"
	$(FLUTTER) clean

test: INSTANCE_URL :=
test:
	@echo "Run the tests"
	$(FLUTTER) test $(T)

analyze:
	@echo "Run the static analysis"
	$(FLUTTER) analyze

build-web: run-build

build-android:
	@echo "Build the Android APK"
	$(FLUTTER) build apk --release $(DEFINES)
	@echo "-> build/app/outputs/flutter-apk/app-release.apk"

build-apk-split:
	@echo "Build the Android APK per ABI"
	$(FLUTTER) build apk --release --split-per-abi $(DEFINES)
	@ls build/app/outputs/flutter-apk/*-release.apk

build-aab:
	@echo "Build the Android App Bundle"
	$(FLUTTER) build appbundle --release $(DEFINES)
	@echo "-> build/app/outputs/bundle/release/app-release.aab"

build-linux:
	@echo "Build the Linux bundle"
	$(FLUTTER) build linux --release $(DEFINES)
	@echo "-> build/linux/x64/release/bundle"

build-macos:
	@echo "Build the macOS app"
	$(FLUTTER) build macos --release $(DEFINES)
	@echo "-> build/macos/Build/Products/Release"

build-ios:
	@echo "Build the iOS app without codesign"
	$(FLUTTER) build ios --release --no-codesign $(DEFINES)
	@echo "-> build/ios/iphoneos"

build-windows:
	@echo "Build the Windows app"
	$(FLUTTER) build windows --release $(DEFINES)
	@echo "-> build/windows/x64/runner/Release"

build-all: run-build
	@for t in $(NATIVE_TARGETS); do $(MAKE) --no-print-directory $$t || exit 1; done

docker-build-web:
	DOCKER="$(DOCKER)" RELEASE_DIR=build/web bash docker/build-release.sh web

docker-build-linux docker-build-android docker-build-aab:
	DOCKER="$(DOCKER)" RELEASE_DIR="$(RELEASE_DIR)" \
		BUILD_NUMBER="$(BUILD_NUMBER)" bash docker/build-release.sh $(@:docker-build-%=%)

docker-build-all: docker-build-web docker-build-linux docker-build-android docker-build-aab
