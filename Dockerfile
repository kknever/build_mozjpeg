FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive
ENV ANDROID_NDK_VERSION=r25c
ENV ANDROID_NDK_HOME=/opt/android-ndk
ENV MOZJPEG_VERSION=4.1.1

RUN apt update && apt install -y \
    git cmake ninja-build nasm wget unzip curl \
    build-essential autoconf automake libtool pkg-config tree \
    && rm -rf /var/lib/apt/lists/*

RUN echo "Downloading Android NDK..." && \
    wget -q https://dl.google.com/android/repository/android-ndk-${ANDROID_NDK_VERSION}-linux.zip && \
    unzip -q android-ndk-${ANDROID_NDK_VERSION}-linux.zip && \
    mv android-ndk-${ANDROID_NDK_VERSION} ${ANDROID_NDK_HOME} && \
    rm android-ndk-${ANDROID_NDK_VERSION}-linux.zip

RUN echo "Downloading mozjpeg..." && \
    git clone --depth 1 --branch v${MOZJPEG_VERSION} https://github.com/mozilla/mozjpeg.git /src/mozjpeg

WORKDIR /src

COPY build-android.sh /src/
RUN chmod +x /src/build-android.sh

CMD ["/src/build-android.sh"]