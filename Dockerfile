# syntax=docker/dockerfile:1.7
#
# StartLux-Prism — CUDA 12 image (tag: cu12). Weights are not part of the image: mount the model at run time.
#
# The sources are cloned during the build (the devel base image ships git):
#   docker build -t startlux-prism:cu12 .

ARG BASE_IMAGE=pytorch/pytorch:2.14.1-cuda12.6-cudnn9-devel
FROM ${BASE_IMAGE}

ARG PRISM_REPO=https://github.com/StartLuxLabs/StartLux-Prism.git
ARG PRISM_REF=main

WORKDIR /opt/StartLux-Prism

RUN git clone --depth 1 --branch "${PRISM_REF}" "${PRISM_REPO}" . \
 && pip install --no-cache-dir -r requirements-cu12.txt

ENV TORCH_EXTENSIONS_DIR=/cache/torch_extensions \
    TRITON_CACHE_DIR=/cache/triton \
    STARTLUX_PRISM_CACHE=/cache/startlux-prism

EXPOSE 8092

# Idle by default: the container just stays up so you can exec in, or pass your own command.
CMD ["tail", "-f", "/dev/null"]
