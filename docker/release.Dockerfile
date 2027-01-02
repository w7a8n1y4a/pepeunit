FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive \
    FLUTTER_HOME=/opt/flutter \
    PUB_CACHE=/home/flutter/.pub-cache \
    PATH=/opt/flutter/bin:/home/flutter/.pub-cache/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates curl git unzip xz-utils zip \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --shell /bin/bash flutter \
    && mkdir /app && chown flutter:flutter /app

COPY docker/install-flutter.sh /usr/local/bin/install-flutter.sh
ARG FLUTTER_VERSION=3.47.7
RUN bash /usr/local/bin/install-flutter.sh "$FLUTTER_VERSION" "$FLUTTER_HOME" \
    && chown -R flutter:flutter "$FLUTTER_HOME"
WORKDIR /app

ARG NATIVE_PLATFORM=linux
RUN case "$NATIVE_PLATFORM" in \
        linux) packages="clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev libstdc++-12-dev" ;; \
        android) packages="openjdk-21-jdk-headless" ;; \
        *) exit 2 ;; \
    esac \
    && apt-get update && apt-get install -y --no-install-recommends $packages \
    && rm -rf /var/lib/apt/lists/*

# Android SDK tools run on Linux x86_64; the release APK targets ARM64.
ARG ANDROID_TOOLS_VERSION=15859902
ARG ANDROID_TOOLS_SHA256=4e4c464f145a7512b57d088ac6c278c03c9eea610886b35a5e0804e74eedf583
# Match flutter.ndkVersion in the pinned Flutter SDK.
ARG ANDROID_NDK_VERSION=28.2.13676358
ENV ANDROID_HOME=/opt/android-sdk \
    JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64
RUN if [ "$NATIVE_PLATFORM" = android ]; then \
        curl --fail --location --retry 3 "https://dl.google.com/android/repository/commandlinetools-linux-${ANDROID_TOOLS_VERSION}_latest.zip" -o /tmp/android-tools.zip \
        && echo "$ANDROID_TOOLS_SHA256  /tmp/android-tools.zip" | sha256sum -c - \
        && mkdir -p "$ANDROID_HOME/cmdline-tools" \
        && unzip -q /tmp/android-tools.zip -d /tmp/android-tools \
        && mv /tmp/android-tools/cmdline-tools "$ANDROID_HOME/cmdline-tools/latest" \
        && rm /tmp/android-tools.zip \
        && chown -R flutter:flutter "$ANDROID_HOME"; \
    fi
USER flutter
RUN if [ "$NATIVE_PLATFORM" = android ]; then \
        sdkmanager="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"; \
        yes | "$sdkmanager" --licenses >/dev/null \
        && "$sdkmanager" "platform-tools" "platforms;android-36" "build-tools;36.0.0" "ndk;${ANDROID_NDK_VERSION}" \
        && flutter config --no-analytics --android-sdk "$ANDROID_HOME" \
        && flutter precache --android_gen_snapshot; \
    else \
        flutter config --no-analytics --enable-linux-desktop && flutter precache --linux; \
    fi

COPY --chown=flutter:flutter pubspec.yaml pubspec.lock ./
COPY --chown=flutter:flutter android/ android/
RUN flutter pub get
# The wrapper script/JAR are gitignored. Flutter normally injects them at
# build time. Install them before warming the Gradle cache.
RUN if [ "$NATIVE_PLATFORM" = android ]; then \
        cd android \
        && cp "$FLUTTER_HOME/bin/cache/artifacts/gradle_wrapper/gradlew" gradlew \
        && cp "$FLUTTER_HOME/bin/cache/artifacts/gradle_wrapper/gradle/wrapper/gradle-wrapper.jar" gradle/wrapper/gradle-wrapper.jar \
        && chmod +x gradlew \
        && printf 'sdk.dir=%s\nflutter.sdk=%s\n' "$ANDROID_HOME" "$FLUTTER_HOME" > local.properties \
        && ./gradlew --no-daemon help; \
    fi
COPY --chown=flutter:flutter lib/ lib/
COPY --chown=flutter:flutter assets/ assets/
COPY --chown=flutter:flutter docs/ docs/
COPY --chown=flutter:flutter tooltip/ tooltip/
COPY --chown=flutter:flutter linux/ linux/
COPY --chown=flutter:flutter web/ web/
COPY docker/package-native.sh docker/package-native.sh

ENTRYPOINT ["bash", "docker/package-native.sh"]
