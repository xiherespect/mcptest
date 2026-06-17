# syntax=docker/dockerfile:1.7

# ============ Stage 1: builder ============
FROM python:3.12-slim AS builder

# 装 uv（钉死版本，生产不用 :latest）
COPY --from=ghcr.io/astral-sh/uv:0.5.11 /uv /uvx /usr/local/bin/

ENV UV_LINK_MODE=copy \
    UV_COMPILE_BYTECODE=1 \
    UV_PYTHON_DOWNLOADS=never

WORKDIR /app

# 先只 copy lock 文件，最大化 layer cache 命中
COPY pyproject.toml uv.lock ./
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --frozen --no-install-project --no-dev

# 再 copy 源码，装项目本身
COPY . .
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --frozen --no-dev


# ============ Stage 2: runtime ============
FROM python:3.12-slim AS runtime

# 运行时只装最小依赖 + 建非 root 用户
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd -r app && useradd -r -g app -d /app -s /sbin/nologin app

WORKDIR /app

# 从 builder 拷已经构建好的 venv + 源码
COPY --from=builder --chown=app:app /app /app

ENV PATH="/app/.venv/bin:$PATH" \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    MCP_PORT=8000

USER app

EXPOSE 8000


# exec 形式，直接用 venv 里的 python，PID 1 = 你的进程，能正确收 SIGTERM
CMD ["python", "server.py"]
