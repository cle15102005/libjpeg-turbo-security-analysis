FROM aflplusplus/aflplusplus:latest

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    build-essential \
    cmake \
    nasm \
    yasm \
    git \
    wget \
    curl \
    python3 \
    python3-pip \
    imagemagick \
    netpbm \
    gdb \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /workspace
