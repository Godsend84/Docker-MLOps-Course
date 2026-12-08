# ---- Stage 1: build ----
FROM python:3.12-slim AS build

# Retrieve pre-compiled uv binary from its official image
COPY --from=ghcr.io/astral-sh/uv:0.9.2 /uv /bin/uv

# Optimize uv settings for container environments
ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never

WORKDIR /app

# Copy dependency manifests alone: this layer is cached
COPY pyproject.toml uv.lock ./
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --frozen --no-install-project --no-dev

# Copy application source code
COPY app/ ./app/
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --frozen --no-dev

# ---- Stage 2: final runtime image ----
FROM python:3.12-slim AS final

# Create a dedicated unprivileged system user
RUN useradd --create-home --uid 1000 appuser

# Install curl for container HEALTHCHECK
RUN apt-get update && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Copy the built virtual environment from stage 1
COPY --from=build --chown=appuser:appuser /app /app
COPY --chown=appuser:appuser app/ ./app/

# Place the virtual environment on PATH
ENV PATH="/app/.venv/bin:$PATH" \
    HF_HOME=/home/appuser/.cache/huggingface

# Switch to the unprivileged user
USER appuser

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=3s --start-period=40s --retries=3 \
    CMD curl -f http://localhost:8000/health || exit 1

ENTRYPOINT ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
