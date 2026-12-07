# Qwen4 local no Windows: Strata e llama.cpp

Scripts para instalar e executar **Qwen4-35B-A3B UD-IQ4_XS**, com versões e hashes fixos.
O perfil principal usa **Strata 0.2.26 / motor 0.1.74, MTP Q8_0 com profundidade 3,
raciocínio high e contexto de 262.144 tokens**. Também há uma alternativa com llama.cpp.

## Requisitos do perfil principal

- Windows x64 e PowerShell 5.1 ou superior, em processo de 64 bits.
- NVIDIA com driver compatível com CUDA 13. Validado em **RTX 3090 de 24 GB**.
- Máquina de referência: i9-14900KF e **128 GB de RAM**. Outras configurações precisam de ajuste; não foram validadas.
- SSD com **70 GB livres** para a instalação inicial. Use NTFS: o script cria um hardlink para a tabela PLE.
- Internet, Git e `curl.exe` (incluído nas versões recentes do Windows). Não é necessário instalar Python nem o CUDA Toolkit.
- GPU livre para o modelo. Execute um motor por vez.

O script mostra a estimativa de espaço adicional e reutiliza os arquivos preparados.
Os dois GGUF originais somam **29,84 GiB**; a preparação acrescenta um trunk de
18,55 GiB, um pack de aproximadamente 0,75 GiB e o runtime MTP de aproximadamente
1,87 GiB. Há downloads temporários e o motor. Nenhum modelo ou binário está no Git.
O suporte opcional a imagens acrescenta um projetor de 903 MB.

## Começar a partir de um clone novo

Abra o PowerShell na pasta em que deseja instalar:

```powershell
git clone https://github.com/alvarolucasno/llama-cpp-qwen-mtp.git
cd llama-cpp-qwen-mtp

# Apenas conferir caminhos e espaço, sem alterar nada:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup-strata-qwen4.ps1 -Plan

# Baixar, verificar e preparar. Não inicia o servidor:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup-strata-qwen4.ps1

# Iniciar em segundo plano:
.\start-strata-qwen4.cmd
```

Abra **http://127.0.0.1:8080**. A API compatível com OpenAI está em
**http://127.0.0.1:8080/v1**, com modelo `qwen4-35b-a3b-ud-iq4_xs`.
O servidor continua após fechar o terminal; não há inicialização automática com o Windows.

```powershell
# Conferir estado:
.\strata-runtime\terminal\current\bin\strata.cmd runtime status --profile qwen4-mtp-high

# Parar:
.\stop-strata-qwen4.cmd
```

A primeira preparação demora e transfere dezenas de GB. Interrupções nos downloads
podem ser retomadas executando o setup novamente. Os arquivos baixados são conferidos
por SHA-256; se um arquivo completo estiver divergente, o script para e informa o caminho.

## O que o setup prepara

1. Baixa os dois GGUF da revisão fixada em [qwen4-model.json](qwen4-model.json).
2. Instala o Terminal privado do Strata dentro de `strata-runtime/`, sem alterar o PATH,
   e o componente de motor assinado no diretório de dados do Strata do usuário.
3. Usa as ferramentas dessa versão para separar o trunk de 40 camadas e gerar
   o pack/tokenizer. `--compat-bf16` converte pequenas projeções densas para BF16;
   os experts continuam com a quantização nativa. Não se promete equivalência
   numérica de todos os pesos após essa preparação.
4. Cria um hardlink do segundo shard sob o nome PLE esperado pelo Strata.
   O nome contém `Q4_K_XL`, mas **os bytes são os mesmos do segundo shard IQ4_XS**;
   não há outro download nem mudança de quantização.
5. Converte o sidecar oficial **MTP Q8_0** da mesma revisão para `mtp-rt/`.
   O sidecar de download é removido após a conversão; os dois GGUF principais são mantidos.
6. Gera `strata-qwen4.json` a partir de
   [strata-qwen4.template.json](strata-qwen4.template.json) e registra o perfil
   `qwen4-mtp-high`, com uma requisição por vez.

As versões e os hashes do instalador, motor e sidecar estão em
[strata-release.json](strata-release.json). A instalação usa os projetos oficiais,
sem redistribuir seus executáveis ou pesos.

## Configuração e raciocínio

| Parâmetro | Perfil principal |
|---|---|
| Modelo | Qwen4-35B-A3B UD-IQ4_XS, quantização dinâmica de aproximadamente 4 bits |
| MTP | Q8_0 separado, ligado, profundidade 3 |
| Contexto total | 262.144 tokens, incluindo entrada, raciocínio e resposta |
| Cache KV | int8; 32.768 tokens residentes na GPU e restante na RAM |
| Raciocínio | high |
| Loop / visão | desligado / opcional, veja abaixo |
| Host / porta | 127.0.0.1 / 8080 |
| Nomes aceitos além de localhost e IPs | `host.docker.internal` |
| Paralelismo | 1 |

O campo genérico `drafting: "off"` é intencional nesta versão:
o adaptador Qwen4 ativa o MTP pelos campos `qwen4_mtp`, `qwen4_mtp_mode: "on"`
e `qwen4_mtp_spec: 3`. Não substitua isso apenas por `drafting: "mtp"`.
Confira o plano e o log do motor para confirmar os argumentos `--mtp` e `--spec 3`.

O JSON local não é versionado. Para regenerá-lo após mover a instalação,
pare o servidor e execute:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\configure-strata-qwen4.ps1 -Force
```

Para experimentar alterações, edite o JSON local com o servidor parado.
O setup preserva um JSON já existente. Um perfil com o mesmo nome pertencente a
outro clone gera erro, sem sobrescrevê-lo; `configure-strata-qwen4.ps1 -Profile outro-nome`
e `start-strata-qwen4.ps1 -Profile outro-nome` permitem usar um nome diferente.
Para parar esse outro perfil, use `strata.cmd runtime stop --profile outro-nome --wait 60`.

### Acesso a partir de contêineres Docker

Um contêiner no Docker Desktop alcança a API em **http://host.docker.internal:8080/v1**.
O Strata recusa com HTTP 403 os nomes de host que não conhece (proteção contra
DNS rebinding) e aceita localhost e endereços IP. Por isso o template inclui
`"allowed_hosts": ["host.docker.internal"]`. O servidor continua escutando somente
em 127.0.0.1, sem exposição na rede local e sem chave de API.

Uma instalação anterior a essa mudança mantém o JSON local sem a chave. Para adotá-la,
pare o servidor, acrescente a linha ao `strata-qwen4.json` logo após `"host"` e inicie
novamente; o Strata só lê a configuração ao iniciar. `configure-strata-qwen4.ps1 -Force`
também traz a chave, mas restaura o template somente texto (veja a seção de imagens).
Enquanto isso, o contêiner pode usar o IP do host no Docker Desktop
(`getent hosts host.docker.internal` dentro do contêiner; em geral `192.168.65.254`).

## Habilitar leitura de imagens

O Qwen4 é multimodal, mas o perfil padrão começa somente com texto. O aviso
**Pictures are off** aparece quando o projetor visual não foi configurado.
Para habilitar em uma instalação existente:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\enable-strata-vision.ps1 -Restart
```

O script baixa o `mmproj-BF16.gguf` da mesma revisão do modelo, confere o SHA-256,
salva uma cópia da configuração anterior em `out/vision-config-backups/` e ativa
o leitor `strata-vision` do motor instalado. `-Restart` aplica a mudança ao perfil
`qwen4-mtp-high`, com verificação da revisão, instância e hash do arquivo.
Sem essa opção, apenas prepara a configuração.

O leitor usa **CPU**, até **1.024 tokens por imagem** e no máximo 16 threads,
para preservar a VRAM do modelo, do MTP e do contexto de 262K. Imagens levam tempo
adicional para serem processadas. `-ImageTokens 2048` permite testar mais detalhe
em troca de mais processamento; `-Threads` ajusta o uso da CPU.

Em um clone novo, a preparação completa com visão pode ser feita diretamente:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup-strata-qwen4.ps1 -WithVision
.\start-strata-qwen4.cmd
```

Após o servidor ficar pronto, atualize a página do chat para que ela reconheça a
nova capacidade. `GET /health` deve retornar `images: true`, e `/v1/models` deve
anunciar `image` nas modalidades de entrada. A API recebe imagens no formato OpenAI
`image_url`, inclusive data URLs em base64, em `messages[].content`.
`configure-strata-qwen4.ps1 -Force` restaura o template somente texto; para voltar
a usar visão, execute o script de habilitação novamente.

## Chamar a API

```powershell
$body = @{
    model = "qwen4-35b-a3b-ud-iq4_xs"
    messages = @(@{ role = "user"; content = "Quanto é 17 vezes 23? Explique brevemente." })
    max_tokens = 2048
    temperature = 0.7
} | ConvertTo-Json -Depth 6

Invoke-RestMethod -Uri "http://127.0.0.1:8080/v1/chat/completions" `
    -Method Post -ContentType "application/json; charset=utf-8" `
    -Body ([Text.Encoding]::UTF8.GetBytes($body))
```

O raciocínio também consome tokens de saída. Um `max_tokens` pequeno pode encerrar
a geração antes da resposta visível. A API escuta somente no computador local;
este projeto não configura autenticação nem publicação do servidor na internet.

## Resultados medidos em 04/12/2026

Comparação com a mesma entrada de **32.742 tokens**, **4.096 gerados**,
raciocínio desligado e sem reaproveitamento de cache:

| Motor | MTP | Prefill (tokens/s) | Geração (tokens/s) | Tempo total |
|---|---|---:|---:|---:|
| llama.cpp b12992 | embutido Q5_K, profundidade 2 | 2.932,4 | 119,7 | 45,70 s |
| Strata 0.1.74 | desligado; suffix lookup ativo | 3.709,5 | 177,9 | 31,88 s |
| Strata 0.1.74 | Q8_0, profundidade 3 | 3.746,1 | **209,7** | **28,29 s** |

No teste de contexto, foram **257.822 tokens de entrada + 4.096 gerados = 261.918**,
com raciocínio high e orçamento de raciocínio de 1.024 apenas nessa requisição.
A geração marcou **178 tokens/s**, o prefill levou 83,93 s e o tempo total foi 108,71 s
(equivalente a 37,68 tokens de saída por segundo de tempo total).
Os três códigos únicos perto do início, meio e fim foram recuperados: **3/3**.
Pico de VRAM: 23.664 MiB; menor RAM livre: 74,44 GiB.

Foram execuções individuais em uma máquina. Geração exclui o tempo de entrada,
e tokens de raciocínio entram nessa contagem. O teste de recall não mede qualidade
geral. Contexto de 1 milhão de tokens não foi validado aqui.
Resumo estruturado: [benchmarks/2026-12-04.json](benchmarks/2026-12-04.json).

Para repetir as requisições sintéticas no servidor que estiver ativo:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\benchmark.ps1 -Case 32k
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\benchmark.ps1 -Case 262k
```

O teste de 32K desliga o raciocínio somente na requisição. O de 262K usa high
com orçamento de 1.024 e exige o perfil de contexto longo. Ambos solicitam 4.096
tokens e desabilitam cache; os resultados, respostas e amostras de GPU vão para
`out/benchmark-*`. O script não troca o motor nem sua configuração. Use `-BaseUri`
para outra porta. Os arquivos em `benchmarks/requests/` contêm somente dados fictícios.

## Alternativa: llama.cpp

```powershell
# Baixa b12992 CUDA 13.5 e os mesmos GGUF, com verificação de hashes:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1

# Pare o Strata antes:
.\stop-strata-qwen4.cmd
.\start-llama-server-qwen4.cmd

# Parar llama.cpp:
.\stop-llama-server.cmd
```

O preset Qwen4 do llama.cpp usa contexto de **65.536**, KV q8_0, Flash Attention,
MTP de profundidade 2 e raciocínio high. A tabela de embeddings n-gram fica na CPU
com leitura sob demanda do SSD. O modelo da API é `Qwen4-35B-A3B`, na mesma porta 8080.

```powershell
.\start-llama-server.ps1 -Model qwen4 -ContextSize 32768 -ReasoningEffort low
.\start-llama-server.ps1 -Model qwen4 -ReasoningEffort off
.\start-llama-server.ps1 -Model qwen4 -NoMtp
```

`setup.ps1 -SkipModels` instala apenas o llama.cpp;
`setup.ps1 -SkipBinaries` baixa/verifica apenas os modelos, inclusive em um clone sem llama.cpp.

## Diagnóstico

- **Falta de espaço:** rode o setup com `-Plan` e instale em outro SSD. Mover o
  clone depois de preparar exige regenerar o JSON e registrar o perfil no novo caminho.
- **Erro de hardlink:** use um volume NTFS local; origem e destino ficam na mesma pasta.
- **Erro de memória:** feche programas que usam VRAM. Os 262K foram validados na
  máquina descrita; reduza `--max-context` e/ou `--kv-resident` no JSON para testar outra configuração.
- **Porta ocupada:** pare o outro motor. Nenhum launcher encerra automaticamente um motor diferente.
- **Strata `stale / owner_host_lost`:** confira `runtime status`; o comando
  `runtime start --profile qwen4-mtp-high --wait 180` tenta recuperar o perfil.
- **Erros de preparação:** confira o caminho indicado. Fontes GGUF são preservadas;
  o setup reaproveita etapas concluídas. Não misture arquivos de outras quantizações.
- **Log:** `strata-qwen4.engine.log` para Strata; `llama-server.err.log` para llama.cpp.
- **Modelo faltando:** execute o setup correspondente antes do launcher.
- **Atualizar o Git:** pare o servidor antes de mudar a configuração; execute o setup
  para conferir dependências. Ele preserva o JSON local; use `configure-strata-qwen4.ps1 -Force`
  para adotar novamente o template publicado.

## Experimentos anteriores

Os launchers antigos e a receita HyperQwen são opcionais e não fazem parte do setup
principal. Veja [experiments/README.md](experiments/README.md).
Downloads dos modelos Qwen3 antigos: `setup.ps1 -Models legacy` (podem ocupar muito espaço).

## English quick start

This repository provides a pinned, reproducible **Windows x64 / NVIDIA** setup for
Qwen4-35B-A3B UD-IQ4_XS. The validated machine has an RTX 3090 24 GB and 128 GB RAM;
other hardware is not validated. Allow 70 GB of free SSD space on NTFS.
Clone this repository, run `setup-strata-qwen4.ps1` with PowerShell, then
`start-strata-qwen4.cmd`. Open http://127.0.0.1:8080.
The setup downloads and verifies the model and official runtime; weights and
binaries are not committed. Default: 262144 context, high reasoning, Q8_0 MTP depth 3,
int8 KV with 32768 GPU-resident tokens, one request at a time.
Use `stop-strata-qwen4.cmd` to stop. See the commands above for PowerShell execution policy.

## Licenças e fontes

A validação sem downloads ou GPU pode ser repetida com `scripts/validate.ps1`;
também roda no GitHub Actions com Windows PowerShell 5.1.

Os scripts deste repositório estão sob a [licença MIT](LICENSE).
Pesos, ferramentas, motores e o submódulo HyperQwen seguem suas próprias licenças;
a licença deste repositório não altera as condições desses projetos.

- [Strata](https://github.com/Niko1221/Strata), [release fixado 0.2.26](https://github.com/Niko1221/Strata/releases/tag/v0.2.26)
- [Qwen4 GGUF / Unsloth](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF)
- [llama.cpp b12992](https://github.com/ggml-org/llama.cpp/releases/tag/b12992)
- [Suporte ao Qwen4 no llama.cpp](https://github.com/ggml-org/llama.cpp/pull/33626)
