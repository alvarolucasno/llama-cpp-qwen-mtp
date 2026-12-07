# Experimentos anteriores, opcionais

O caminho recomendado está no README da raiz: Qwen4 com Strata.
Estes experimentos são preservados para consulta e não são instalados pelo setup principal.
Seus modelos ocupam espaço adicional e as combinações abaixo não foram revalidadas
na atualização de 07/12/2026. Pare o motor que usa a GPU antes de iniciar outro.

## HyperQwen / Qwen3.8 27B

A receita de terceiros é um submódulo fixado no commit
`95ac251bc3b71017c883e83004cf4fb188d066a4` do projeto
[syv-ai/qwen38-27b-rtx3090](https://github.com/syv-ai/qwen38-27b-rtx3090).
O código e sua licença permanecem no submódulo; a personalização local está em
`hyperqwen.override.yaml`, com imagem fixada pela revisão.

```powershell
git submodule update --init experiments/qwen38-27b-rtx3090
.\start-hyperqwen.ps1
.\stop-hyperqwen.ps1
```

Execute os launchers a partir da raiz do repositório. Exige Docker Desktop com
WSL2 e acesso NVIDIA. A primeira execução baixa imagem e pesos e prepara o modelo;
consulte o README do submódulo e os logs do Docker para os requisitos específicos.
A API escuta em `http://127.0.0.1:18020/v1`. Credenciais devem ficar em `.env` local,
que é ignorado pelo Git.

## vLLM / NVFP4

`start-vllm-nvfp4.cmd` usa Docker com `vllm/vllm-openai:v0.24.0`,
modelo `unsloth/Qwen3.6-27B-NVFP4`, contexto 2.048 e KV fp8.
A API é `http://127.0.0.1:8000/v1`; pare com `stop-vllm-nvfp4.cmd`.
O launcher substitui um container anterior chamado `qwen36-nvfp4-vllm`.
Esse modelo usa Safetensors, não os GGUF do setup principal. Na RTX 3090,
o experimento anterior usou emulação via Marlin, com aproximadamente 7,6 tokens/s.

## llama.cpp antigo e pi-tune

`setup.ps1 -Models legacy` baixa novamente Qwen3.8 27B, Qwen3.6 35B-A3B
e Qwen3.8 Flash Next para os launchers correspondentes da raiz.
O Flash Next usa experts na CPU e não tem MTP nesse preset.

O preset `start-llama-server-pi-tune.cmd` é opcional e requer colocar manualmente
`Qwen3.6-27B-MTP-pi-tune-Q4_K_M.gguf` em `models/mtp/pi-tune/`.
Ele usa o binário b12992 instalado por `setup.ps1`, contexto 131.072, KV q8_0,
MTP de profundidade 2 e raciocínio desligado. Essa combinação pode exceder a VRAM;
não faz parte da configuração Qwen4 validada.
