# syntax=docker/dockerfile:1.7
#
# StartLux-Prism — CUDA 12 image (tag: cu12). Weights are not part of the image: mount the model at run time.
#
# The sources are cloned by the workflow (git clone → ./StartLux-Prism-main) and copied in; the image itself needs no git:
#   git clone --depth 1 https://github.com/StartLuxLabs/StartLux-Prism.git StartLux-Prism-main && docker build -t startlux-prism:cu12 .

ARG BASE_IMAGE=pytorch/pytorch:2.14.1-cuda12.6-cudnn9-devel
FROM ${BASE_IMAGE}

WORKDIR /opt/StartLux-Prism

COPY StartLux-Prism-main/ ./

# PIP_BREAK_SYSTEM_PACKAGES lifts PEP 668 (the base image's Python is EXTERNALLY-MANAGED, so pip would refuse to install);
# it stays in the image, so a later `pip install` inside the container works too.
ENV PIP_BREAK_SYSTEM_PACKAGES=1 \
    TORCH_EXTENSIONS_DIR=/cache/torch_extensions \
    TRITON_CACHE_DIR=/cache/triton \
    STARTLUX_PRISM_CACHE=/cache/startlux-prism

RUN pip install --no-cache-dir -r requirements-cu12.txt

EXPOSE 8092

# Idle by default: the container just stays up so you can exec in, or pass your own command.
CMD ["tail", "-f", "/dev/null"]
