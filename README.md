# llama.cpp Qwen3.6 MTP RTX 3090

Configuracao local para rodar Qwen3.6 MTP no `llama.cpp` em Windows com RTX 3090.

## Modelos

Os GGUF nao ficam versionados no Git por tamanho. O script `setup.ps1` baixa:

- `unsloth/Qwen3.6-27B-MTP-GGUF` como `models/mtp/Qwen3.6-27B-MTP-UD-Q4_K_XL.gguf`
- `unsloth/Qwen3.6-35B-A3B-MTP-GGUF` como `models/mtp/35b-a3b/Qwen3.6-35B-A3B-MTP-UD-Q4_K_M.gguf`

## Instalar

```powershell
cd "C:\Users\ALVAR\Documents\projetos\llama cpp"
.\setup.ps1
```

O setup baixa o release `b9186` do `llama.cpp` para CUDA 13.1 e os dois modelos MTP.

## Iniciar

27B MTP:

```powershell
.\start-llama-server-27b-mtp.cmd
```

35B-A3B MTP:

```powershell
.\start-llama-server-35b-a3b-mtp.cmd
```

Parar:

```powershell
.\stop-llama-server.cmd
```

Servidor:

```text
http://127.0.0.1:8080
```

## Configuracao aplicada

Ambos os presets usam:

```text
-c 131072
--parallel 1
--cache-type-k q4_0
--cache-type-v q4_0
--cache-type-k-draft q4_0
--cache-type-v-draft q4_0
--flash-attn on
-ngl 999
--reasoning on
--spec-type draft-mtp
--spec-draft-n-max 3
```

Notas:

- MTP no `llama.cpp` nao suporta `--mmproj` neste fluxo, entao os presets sao texto-only.
- O 35B-A3B com 128k fica muito perto do limite da RTX 3090 de 24 GB. Feche apps que usem VRAM se houver erro de memoria.
- `--spec-draft-n-max 3` foi melhor que `6` nos testes locais desta maquina.
