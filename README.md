# StartLux-Prism — Docker 镜像（tag: `cu12`）

[StartLuxLabs/StartLux-Prism](https://github.com/StartLuxLabs/StartLux-Prism) 的 CUDA 12 镜像。源码由 GitHub Actions
用 git 克隆到 `StartLux-Prism-main/` 后 `COPY` 进镜像（镜像内不需要 git），再 `pip install -r requirements-cu12.txt`；
不含模型权重，运行时卷挂载。镜像不带入口脚本，默认命令是空转，服务怎么起由你在 `docker run` / `docker exec` 里决定。

## Dockerfile

```dockerfile
FROM pytorch/pytorch:2.14.1-cuda12.6-cudnn9-devel
WORKDIR /opt/StartLux-Prism
COPY StartLux-Prism-main/ ./
ENV PIP_BREAK_SYSTEM_PACKAGES=1 \
    TORCH_EXTENSIONS_DIR=/cache/torch_extensions \
    TRITON_CACHE_DIR=/cache/triton \
    STARTLUX_PRISM_CACHE=/cache/startlux-prism
RUN pip install --no-cache-dir -r requirements-cu12.txt
CMD ["tail", "-f", "/dev/null"]
```

torch 2.14.1+cu126 与 Triton 3.8.0 由基镜像提供，`requirements-cu12.txt` 里的 torch 已满足，不会重复下载。

`PIP_BREAK_SYSTEM_PACKAGES=1` 是绕 PEP 668：基镜像的 Python 带 `EXTERNALLY-MANAGED` 标记（Ubuntu 24.04 / Python 3.12
起默认），不设的话 `pip install` 直接报 `error: externally-managed-environment`。容器里没有系统环境可破坏，而且这个变量
在镜像里常驻，你后续 `docker exec` 进去再 `pip install` 也不用再处理。

选 `-devel` 而不是 `-runtime`：上游内核是首次启动时现场编译的，需要 nvcc + g++；devel 变体自带整套 CUDA 12.6 工具链和
`build-essential`，镜像因此能直接跑（代价是体积比 runtime 大几 GB）。

## 构建（GitHub Actions，仅手动）

Actions → **Build cu12 image** → Run workflow。

| 输入        | 默认   | 说明                       |
| ----------- | ------ | -------------------------- |
| `prism_ref` | `main` | 上游分支或 tag             |
| `image_tag` | `cu12` | 镜像 tag（同时用于产物名） |

流程：checkout（只取本仓库的 Dockerfile）→ `git clone --depth 1 ... StartLux-Prism-main`（在 runner 上，不进镜像）→
buildx 构建（`COPY StartLux-Prism-main/ ./`，`outputs: type=docker,dest=` 直接落 tar）→ gzip + sha256 →
`actions/upload-artifact@v4`。全程无 GPU、不 push、不启动容器。产物保留 30 天。

产物：`startlux-prism-cu12-<run_number>`（zip，内含 `startlux-prism-cu12.tar.gz` + `SHA256SUMS`）。

本地等价构建（先克隆，构建上下文需要这个目录）：

```bash
git clone --depth 1 https://github.com/StartLuxLabs/StartLux-Prism.git StartLux-Prism-main
docker build -t startlux-prism:cu12 .
```

## 运行

```bash
unzip startlux-prism-cu12-<run_number>.zip
sha256sum -c SHA256SUMS                       # 可选
docker load -i startlux-prism-cu12.tar.gz     # 载入后镜像名即 startlux-prism:cu12
```

默认命令是 `tail -f /dev/null`，所以直接 `run` 会得到一个空转的容器；两种用法：

```bash
# A. 先起来，再 exec 进去手动起服务
docker run -d --gpus all --name prism -p 8092:8092 \
  -v /srv/models/StartLux-Decision-v1.1-9B-AutoThink-GGUF:/models:ro \
  -v prism-cache:/cache startlux-prism:cu12
docker exec -it prism bash

# B. 直接覆盖默认命令（等价于在容器里执行这一行）
docker run --gpus all -p 8092:8092 \
  -v /srv/models/StartLux-Decision-v1.1-9B-AutoThink-GGUF:/models:ro \
  -v prism-cache:/cache startlux-prism:cu12 \
  python -m startlux_prism.server \
    --gguf /models/StartLux-Decision-v1.1-9B-AutoThink-Q4_K_M.gguf \
    --model-dir /models --host 0.0.0.0 --port 8092
```

模型目录需含 GGUF 文件以及该版本的 `config.json`、`decision_config.json`、tokenizer、chat template；读图再加
`mmproj-*.gguf`（用 `--mmproj` 指定）。就绪后 `GET /health`、`POST /v1/systemone`。

### 环境变量

镜像只预设三个缓存变量，其余参数一律走 `python -m startlux_prism.server` 的命令行（没有包装脚本）：

| 变量                   | 镜像内默认值            | 说明               |
| ---------------------- | ----------------------- | ------------------ |
| `TORCH_EXTENSIONS_DIR` | `/cache/torch_extensions` | 编译好的 CUDA 扩展 |
| `TRITON_CACHE_DIR`     | `/cache/triton`         | Triton 内核缓存    |
| `STARTLUX_PRISM_CACHE` | `/cache/startlux-prism` | int8 校准文件      |

想换位置就 `-e` 覆盖；目录会由 torch / 上游自己创建（`engine/model.py` 保存校准文件时 `makedirs(exist_ok=True)`），
不需要预先建目录。

### 缓存

首次启动会编译 CUDA 扩展并（用 int8 时）生成校准文件，都落在 `/cache` 下，挂个卷即可复用，否则重建容器要重编：

```bash
docker run --gpus all -p 8092:8092 \
  -v /srv/models/M:/models:ro -v prism-cache:/cache \
  startlux-prism:cu12 python -m startlux_prism.server --gguf /models/x.gguf --model-dir /models
```

| 路径                      | 内容               |
| ------------------------- | ------------------ |
| `/cache/torch_extensions` | 编译好的 CUDA 扩展 |
| `/cache/triton`           | Triton 内核缓存    |
| `/cache/startlux-prism`   | int8 校准文件      |

## 首次启动：现场编译 CUDA 内核

上游的 CUDA 内核（`startlux_prism/csrc`）在**首次启动时针对当前 GPU 架构编译**（`CUDA_HOME` 下的 nvcc，架构取自当前卡，
可用 `STARTLUX_PRISM_CUDA_ARCH` 覆盖，如 `86`/`90a`）。基镜像用 `-devel` 变体，nvcc、`cuda-cudart-dev`、`g++` 都在，
所以容器能直接编译，无需额外装包。

- 首次启动多花约 3–4 分钟，之后从缓存卷加载（见上一节，务必挂 `TORCH_EXTENSIONS_DIR`）。
- CUDA 12.6 的 nvcc 不认 `sm_120`（RTX 50 系）；要在 50 系上跑，把基镜像与工具链换成 12.8+ 一套。
- 想让镜像更小、且接受运行时自己补工具链，可用 `docker build --build-arg BASE_IMAGE=pytorch/pytorch:2.14.1-cuda12.6-cudnn9-runtime ...`。

## 其他限制

- 模型权重为 CC BY-NC 4.0（非商用），故不打进镜像。
- `--precision mxfp4` 的可选 CUTLASS 内核（`libmxfp4_cutlass.so`）需按 Blackwell 架构单独编译，不在镜像内。
