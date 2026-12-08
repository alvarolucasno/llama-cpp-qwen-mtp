# Qwen4 local no Windows: Strata e llama.cpp

Scripts para instalar e executar **Qwen4-35B-A3B UD-IQ4_XS**, com versões e hashes fixos.
O perfil padrão usa **Strata 0.2.29 / motor 0.1.77, MTP Q8_0 atualizado com profundidade 3,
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
5. Converte o sidecar oficial **MTP Q8_0 atualizado em 07/12** para o runtime
   versionado `mtp-rt-400b9113/`. A revisão e o SHA do MTP são fixados separadamente
   dos GGUF principais. O recibo `source.json` registra a origem e os hashes dos
   arquivos convertidos; tamanho de arquivo sozinho não identifica a versão.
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

O template usa `drafting: "mtp"`, com o caminho do runtime em `qwen4_mtp`,
`qwen4_mtp_mode: "on"` e `qwen4_mtp_spec: 3`. Os scripts verificam o plano efetivo;
confira também o log do motor para confirmar `--mtp` e `--spec 3`.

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

## Atualizar somente o MTP do Strata

```powershell
git pull
# Ao migrar de uma versão anterior do Strata, prepare primeiro o runtime fixado:
.\stop-strata-qwen4.cmd
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup-strata-qwen4.ps1 -WithVision
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\update-strata-mtp.ps1 -Restart
```

O script baixa apenas o sidecar Q8_0 de aproximadamente **2 GB**, verifica seu
SHA-256, converte em uma pasta nova e preserva o runtime anterior para retorno.
Não é necessário baixar os GGUF principais novamente nem refazer o trunk/pack.
O MTP atual vem da revisão Unsloth `400b9113d44de8dfb8541a690aebbeaf8f597d3b`,
que incorpora a atualização oficial de 07/12/2026. Os GGUF principais continuam
na revisão original de `qwen4-model.json`; o Strata usa o MTP separado.

Sem `-Restart`, o script prepara os arquivos e edita a configuração, deixando a
aplicação para o próximo início do perfil. `-PrepareOnly` apenas prepara os arquivos.
`-DraftTokens 2` ou `-DraftTokens 3` permite comparar as profundidades; sem essa
opção, uma configuração existente mantém sua profundidade. O setup também aplica
a versão do MTP declarada no manifesto, preservando os demais ajustes locais.

O JSON anterior fica em `out/mtp-config-backups/`; para retornar, pare o Strata,
restaure o JSON desse backup e inicie o perfil novamente. O diretório antigo
`mtp-rt/` fica preservado. A atualização acima é do **Strata**: no preset alternativo
do llama.cpp, os GGUF originais ainda contêm a cabeça MTP antiga. O Unsloth oferece
um procedimento separado para atualizar a cabeça embutida.

Fontes: [atualização oficial Qwen](https://huggingface.co/Qwen/Qwen4-35B-A3B/commit/e45bb9529f2e6c3f4c2c91984926a3e1619f296d)
e [MTP e atualização dos GGUF pelo Unsloth](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/blob/main/MTP/README.md).

## Comparar ou selecionar DFlash2

O release 0.2.29 também oferece DFlash2 para NVIDIA RTX 20 ou mais recente.
O preset padrão continua MTP. Para selecionar DFlash2 em uma instalação pronta:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\set-strata-drafting.ps1 -Mode dflash2 -Restart

# Retornar ao MTP atualizado:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\set-strata-drafting.ps1 -Mode mtp -Restart
```

O script baixa o drafter RadixArk de 790 MB, na revisão fixada em
`strata-release.json`, verifica os hashes e usa o conversor do Strata para preparar
o pack de 223 MB. A opção DFlash2 usa janela 6, confiança 0,35 e um drafter por vez;
os pesos MTP ficam disponíveis para voltar a esse modo. Há backup do JSON em
`out/drafting-config-backups/`. Sem `-Restart`, a configuração é preparada sem
iniciar o servidor. O script confere o plano do motor antes de aplicar a escolha.

Em uma instalação nova, `setup-strata-qwen4.ps1 -WithVision -WithDflash2` prepara
modelo, visão e DFlash2, sem iniciar o serviço. Depois use `start-strata-qwen4.cmd`.
O perfil mantém o nome `qwen4-mtp-high` também quando DFlash2 é escolhido.
Ganhos variam conforme o texto e o hardware; compare usando a mesma requisição.

Para comparar sem reutilizar o cache de entrada, reinicie o runtime entre rodadas.
`cache_prompt=false` na requisição não foi suficiente em todas as repetições do
Strata; o script de benchmark rejeita uma execução cujo retorno informe cache.

Referência: [Strata 0.2.29](https://github.com/Niko1221/Strata/releases/tag/v0.2.29).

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

## Medições da atualização em 08/12/2026

RTX 3090 24 GB, mesmo prompt de **32.742 tokens**, **4.096 tokens de saída**,
raciocínio desligado na requisição, contexto 262.144 e cache de entrada zerado.
Os candidatos tiveram duas rodadas; o MTP antigo teve uma referência.

| Motor | Drafter | Geração média | Prefill médio | Tempo total médio |
|---|---|---:|---:|---:|
| 0.1.74 | MTP anterior, profundidade 3 | 197,5 tok/s | 3.522,2 tok/s | 30,06 s |
| 0.1.74 | MTP atualizado, profundidade 2 | 206,3 tok/s | 3.662,3 tok/s | 28,83 s |
| 0.1.74 | MTP atualizado, profundidade 3 | 214,8 tok/s | 3.631,0 tok/s | 28,11 s |
| 0.1.77 | MTP atualizado, profundidade 3 | 214,7 tok/s | 4.741,8 tok/s | 26,03 s |
| 0.1.77 | DFlash2, janela 6, confiança 0,35 | **228,1 tok/s** | **4.809,5 tok/s** | **24,78 s** |

No motor novo, a ordem foi MTP, DFlash2, DFlash2, MTP, com reinício entre rodadas.
Uma repetição anterior que reutilizou 32.737 tokens de cache foi descartada e refeita.
O DFlash2 foi aproximadamente **6,2% mais rápido na geração** e reduziu o tempo
total em aproximadamente **4,8%** em relação ao MTP atualizado no mesmo motor.
São resultados deste prompt, com duas medições por candidato, sem garantia de ganho
para outros tipos de texto. A reserva local de VRAM era 1.280 MiB; o template portátil
usa 512 MiB. Dados: [benchmarks/2026-12-08.json](benchmarks/2026-12-08.json).

Em uma validação individual anterior à comparação abaixo, o DFlash2 passou no teste
de contexto próximo ao limite: **257.822 tokens
de entrada + 4.096 de saída**, sem cache de entrada reaproveitado, raciocínio high
com orçamento de 1.024 somente nessa requisição, e recuperação dos três códigos
no início, meio e fim (**3/3**). Prefill: **3.655 tok/s**, geração: **185,9 tok/s**,
tempo total: **92,64 s**. O pico amostrado de VRAM foi 22.024 MiB, com pelo menos
2.299 MiB livres. Tokens de raciocínio entram na contagem de geração.
O teste curto de imagem identificou corretamente a versão na captura e retornou
a conta solicitada, com o leitor na CPU. Esses testes verificam funcionamento;
não constituem avaliação geral de qualidade. O modo deixado ativo nesta máquina
foi DFlash2; o template do repositório continua escolhendo MTP por padrão.

### Comparação direta com contexto quase cheio

MTP atualizado e DFlash2 foram comparados no **mesmo motor 0.1.77**, com
**257.822 tokens de entrada + 4.096 gerados = 261.918 de 262.144 tokens**.
Raciocínio high, orçamento de raciocínio 1.024 somente na requisição, KV int8,
32.768 tokens residentes na GPU e reserva efetiva de VRAM de 1.280 MiB.
Foram duas rodadas por modo na ordem **MTP, DFlash2, DFlash2, MTP**, com processo
novo e cache de entrada zero em todas elas. Os demais argumentos do motor e a
requisição foram iguais; não havia imagens nem requisições concorrentes.

| Drafter | Geração média | Prefill médio | Tempo total médio | Recuperação por rodada |
|---|---:|---:|---:|---:|
| MTP Q8_0 atualizado, profundidade 3 | 179,25 tok/s | 3.574,0 tok/s | 95,10 s | 3/3 |
| DFlash2, janela 6, confiança 0,35 | **186,90 tok/s** | 3.562,2 tok/s | **94,35 s** | 3/3 |

O DFlash2 teve média **4,27% maior na geração**, mas o tempo completo caiu apenas
**0,78% (0,74 s)**. A leitura da entrada levou cerca de 72 s em ambos os modos.
Contando essa leitura, a saída por segundo total foi 43,09 com MTP e 43,41 com
DFlash2. A geração inclui raciocínio e resposta visível.

As rodadas de geração foram MTP **172,7 / 185,8 tok/s** e DFlash2
**184,4 / 189,4 tok/s**. Há sobreposição entre os resultados; duas medições de um
único prompt não estabelecem vantagem geral. Os três códigos no início, meio e
fim foram recuperados nas quatro rodadas, o que verifica somente essa tarefa.
O maior uso de VRAM amostrado foi 23.187 MiB com MTP e 22.293 MiB com DFlash2,
incluindo outros processos da GPU. Os caches de arquivos do Windows não foram
limpos. Ao final, o perfil principal foi restaurado com DFlash2 e raciocínio high.

Condições, rodadas, médias e versões dos drafters:
[benchmarks/2026-12-08-context-262k.json](benchmarks/2026-12-08-context-262k.json).
Para repetir, selecione cada modo com `set-strata-drafting.ps1`, reinicie entre
rodadas e execute `scripts/benchmark.ps1 -Case 262k` na mesma ordem.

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
