$ErrorActionPreference = "Stop"

$cache = Join-Path $env:USERPROFILE ".cache\huggingface"
New-Item -ItemType Directory -Force -Path $cache | Out-Null

$existing = docker ps -a --filter name=qwen36-nvfp4-vllm --format "{{.ID}}"
if ($existing) {
    docker rm -f qwen36-nvfp4-vllm | Out-Null
}

docker run -d `
    --name qwen36-nvfp4-vllm `
    --gpus all `
    --ipc=host `
    --shm-size 32g `
    -p 127.0.0.1:8000:8000 `
    -v "${cache}:/root/.cache/huggingface" `
    -e VLLM_MEMORY_PROFILER_ESTIMATE_CUDAGRAPHS=0 `
    vllm/vllm-openai:v0.24.0 `
    unsloth/Qwen3.6-27B-NVFP4 `
    --trust-remote-code `
    --dtype bfloat16 `
    --max-model-len 2048 `
    --gpu-memory-utilization 0.94 `
    --enforce-eager `
    --max-num-seqs 1 `
    --max-num-batched-tokens 2048 `
    --language-model-only `
    --mm-processor-cache-gb 0 `
    --skip-mm-profiling `
    --kv-cache-dtype fp8

if ($LASTEXITCODE -ne 0) { throw "vLLM container startup failed." }

Write-Host "Started qwen36-nvfp4-vllm on http://127.0.0.1:8000/v1"
Write-Host "Check readiness with: docker logs -f qwen36-nvfp4-vllm"
