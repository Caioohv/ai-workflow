# ai-workflow

Um workflow de desenvolvimento assistido por IA compatível com **Codex**, **Claude Code** e **Google Antigravity (Gemini)**, focado em eficiência de tokens.

## Como funciona

Dois pipelines complementares cobrem diferentes formas de trabalho:

**Pipeline de tasks** — para desenvolvimento estruturado: spec com critérios de aceite, implementação, revisão independente.

```
todo → in-progress → to-review → done
 ↑                       │ rejeitada: "## Review" com os problemas, no mesmo arquivo
 └───────────────────────┘ (bloqueada para você depois de 2 rodadas)
```

A spec é curta: objetivo, critérios de aceite testáveis, linha `**Skills:**`, linha
`**Review:**` e o que fica fora do escopo. Ela diz o que precisa ser verdade no fim,
e o implementer decide como. A pasta é o status, sem campo para editar.

O `implementer-auto` roda a fila e faz um commit por task, com o trailer
`Task: NN-slug`, que o reviewer usa para achar a mudança. A revisão depende da linha
`**Review:**`, que o spec-creator preenche:

- `now` para tasks de risco (Skills com `secure-coding`, `database-persistence` ou
  `api-design`) e para fundações em que as próximas tasks se apoiam (schema, auth,
  módulos compartilhados, setup). O review acontece logo depois da implementação. Na
  rejeição, o mesmo implementer corrige e o mesmo reviewer confere, com o contexto
  ainda carregado.
- `batch` para o resto. A task é commitada depois do `verify.sh` e espera em
  `to-review/`. A cada N tasks (padrão 5) e no fim da fila, um único reviewer avalia
  o lote, commit por commit, e também procura incoerências entre as tasks. Uma task
  rejeitada volta para `todo/` e é corrigida antes das próximas, porque tem o menor
  número.

Mude o N com `/implementer-auto 10`, ou de vez com uma linha `**Review batch:** 10`
no `definition.md`. Com `1`, toda task é revisada na hora.

O reviewer só rejeita por critério de aceite não atendido, check quebrado, bug no
escopo, falha de segurança, anti-padrão de performance grave, violação de ADR ou
mudança fora do escopo. O resto vira nota, listada no relatório final. Implementer e
reviewer respondem em linhas fixas, e o orquestrador não relê arquivos.

**Pipeline de steps** — para execução ágil a partir de uma lista de tarefas simples.

```
descrição → todo.md → steps/todo → steps/in-progress → steps/done (com resumo)
                                         ↓ bloqueado
                          volta para steps/todo com nota "Blocked"
```

Cada step tem uma linha `**Skills:**` com as skills que o executor deve carregar, uma
linha `**Depends:**` com os steps sem os quais ele não roda e uma seção `## Check` com a
verificação objetiva. O `define-steps` escolhe as skills uma vez por lista, com
`workflow/templates/skills-guide.md`: no máximo 3 por step, nenhuma em trabalho
mecânico, `secure-coding` sempre que o step lida com entrada do usuário, auth, acesso a
dados ou segredos, e `design-tools` em tudo que cria ou muda UI visível. Specs de task
têm as mesmas linhas `**Skills:**` e `**Depends:**`, usadas pelo implementer e pelo reviewer.

O `executor-auto` pega o próximo step com `workflow/queue.sh steps`, que já separa os
bloqueados e os que esperam outro step: nenhum subagente é aberto só para descobrir que
não pode rodar. Um mesmo executor atende até 4 steps seguidos, sem recarregar o contexto
do projeto. Cada step é verificado com `workflow/verify.sh --changed` (só os testes
afetados) e a suíte completa roda uma vez no fim da execução; o que falhar ali aparece em
"Needs you". O executor devolve um relatório de 6 linhas, que o `executor-auto`
transforma no commit. Um step que depende de você volta para `steps/todo/` com o motivo
e é retomado na próxima execução do `executor-auto`.

**Tarefas manuais (`workflow/manual-tasks/`)** — sempre que houver alguma ação que precise ser realizada pelo usuário (ex.: acessar servidor, configurar banco de dados, obter/configurar credenciais e chaves externas), os agentes criam um arquivo `.md` em `workflow/manual-tasks/` a partir de `workflow/templates/manual-task.md`. O arquivo diz onde fazer cada coisa (VPS via SSH, terminal local, painel do provedor), traz comandos prontos para copiar e colar com os valores reais do projeto, lista os valores que só você tem (senhas, IPs) e termina com um comando para conferir e o que ele desbloqueia. Ao terminar, mude o Status para `done` e rode de novo o `executor-auto`. O `orchestrator` lista as manual tasks pendentes antes de qualquer outra recomendação.

**Decisões (`workflow/decisions/`)** — decisões técnicas significativas e difíceis de reverter (banco, ORM, estratégia de auth, estilo de API) viram ADRs curtos a partir de `workflow/templates/adr.md`. Os agentes leem os ADRs relevantes antes de especificar, implementar ou revisar, e o reviewer rejeita mudanças que violem um ADR aceito sem outro que o substitua.

## Setup

```bash
./setup.sh ~/seu-projeto
cd ~/seu-projeto
```

Abra o seu assistente preferido na pasta do projeto e inicialize:

* **No Codex:**
  ```text
  $discover
  ```
* **No Claude Code:**
  ```bash
  /discover
  ```
* **No Antigravity (Gemini):**
  ```bash
  /discover
  ```

Para atualizar um projeto existente:

```bash
./setup.sh ~/seu-projeto --update
```

O setup instala os três harnesses. A atualização também adiciona suporte ao Codex
em projetos que já usam Claude Code ou Antigravity. O estado em `workflow/` é
preservado; só os templates e os scripts `workflow/verify.sh`, `workflow/context.sh` e
`workflow/queue.sh` são atualizados, junto com agentes, skills e regras do framework. O
`workflow/codebase-map.md` é criado se ainda não existir.

Em `AGENTS.md`, `CLAUDE.md` e `GEMINI.md`, o instalador atualiza apenas o bloco entre
`<!-- ai-workflow:begin -->` e `<!-- ai-workflow:end -->`, no fim do arquivo, e mantém
o resto. Coloque suas regras do projeto fora desse bloco. Esses marcadores são
reservados ao setup.

Agentes, skills e regras criados no próprio projeto não são tocados, e um
`.claude/settings.json` existente é mantido. O setup registra em
`workflow/.ai-workflow-manifest` os arquivos que instalou; no `--update`, remove só
os que saíram do framework.

## Usando com Codex

O Codex carrega as instruções de `AGENTS.md` e descobre as skills em
`.agents/skills/`, compartilhadas com o Antigravity. O setup mantém as configurações
do Claude em `.claude/`.

No Codex, invoque as skills com `$nome-da-skill` ou peça pelo nome em linguagem
natural. No CLI e na extensão IDE, `/skills` permite consultar as skills disponíveis.
Os exemplos com `/nome` nas outras seções são para Claude Code e Antigravity.
Use `$nome` para executar a mesma etapa no Codex.

```text
$discover
$spec-creator adicionar login com email e senha
$implementer-auto
$reviewer
```

Para o pipeline de steps:

```text
$todo-planner criar um app nuxt
$define-steps-auto workflow/todos/01-criar-app-nuxt-todo.md
$executor-auto
```

`$implementer-auto` processa a fila de tasks com um commit por task e revisão na hora ou em lote, como no Claude Code.
Os orquestradores usam subagentes quando a sessão oferece essa capacidade e
entregam a cada worker o caminho da skill e os arquivos de contexto. Quando a
delegação está indisponível, executam as etapas na sessão atual e informam que a
revisão ocorreu nessa mesma sessão. Itens bloqueados são registrados e os demais
itens elegíveis continuam. As permissões da sessão continuam valendo nas rotinas
automáticas.

Você pode alternar entre harnesses: todos usam os mesmos arquivos e status em
`workflow/`. Após instalar ou atualizar, reabra a sessão se as skills não aparecerem.

Referências: [instruções com AGENTS.md](https://learn.chatgpt.com/docs/agent-configuration/agents-md),
[skills do Codex](https://learn.chatgpt.com/docs/build-skills) e
[subagentes](https://learn.chatgpt.com/docs/agent-configuration/subagents).

## Agentes

Não sabe por onde começar ou qual é o próximo passo? Use o `orchestrator`
(`/orchestrator` no Claude Code e no Antigravity, `$orchestrator` no Codex). Ele lê
o estado de `workflow/`, resume como o workflow funciona, indica o próximo comando
e lista as alternativas. É somente leitura: orienta, mas não executa outros agentes.

### Pipeline de tasks (desenvolvimento estruturado)

| Agente | Invocação | Descrição |
|--------|-----------|-----------|
| `orchestrator` | `/orchestrator [pergunta]` | Orienta: indica o próximo passo, as possibilidades e resume o workflow |
| `discover` | `/discover` | Entrevista você para definir o projeto → `workflow/definition.md` |
| `spec-creator` | `/spec-creator <brief>` | Cria uma spec de task, pode fazer perguntas |
| `spec-creator-auto` | `/spec-creator-auto <brief>` | Cria uma spec de task sem perguntar nada |
| `implementer` | `/implementer <task>` | Implementa uma task (ou corrige a última rodada de `## Review`), verifica e move para `to-review/`; não faz commit |
| `reviewer` | `/reviewer [task]` | Aprova ou devolve a task para `todo/` com os problemas; sem caminho, revisa todo o `to-review/` como um lote |
| `implementer-auto` | `/implementer-auto [N]` | Roda a fila sem supervisão: implementa, revisa (na hora ou em lotes de N) e faz um commit por task |
| `design-system` | `/design-system` | Define design system (cores, fontes, espaçamentos) → `workflow/design.md` |
| `security-scan` | `/security-scan [escopo]` | Varre o projeto com o checklist OWASP da `secure-coding` e gera um relatório priorizado; só leitura (Claude Code) |
| `perf-scan` | `/perf-scan [escopo]` | Varre o projeto com o modo auditoria da `performance` (polling, I/O em loop, queries sem limite, event loop, bundle) e gera um relatório priorizado; só leitura (Claude Code) |

### Pipeline de steps (execução de lista de tarefas)

| Agente | Invocação | Descrição |
|--------|-----------|-----------|
| `todo-planner` | `/todo-planner <descrição>` | Transforma uma descrição livre em um `todo.md` de passos pequenos, executáveis e verificáveis (alimenta o `define-steps`) |
| `define-steps` | `/define-steps <todo.md>` | Expande um todo.md em step specs, pode fazer perguntas |
| `define-steps-auto` | `/define-steps-auto <todo.md>` | Expande um todo.md em step specs sem perguntar nada |
| `executor` | `/executor <step>` | Executa um step, verifica com `workflow/verify.sh` e move para `done/` com resumo, ou de volta para `todo/` com nota "Blocked" |
| `executor-auto` | `/executor-auto` | Roda os steps pendentes em sequência, um subagente novo por step e um Conventional Commit por step concluído; lista no fim o que precisa de você |

### Modelo, esforço e ferramentas de cada agente (Claude Code)

Cada agente em `.claude/agents/` declara no frontmatter o modelo (`model`), o esforço
de raciocínio (`effort`) e as ferramentas que pode usar (`tools`). A regra: modelo
rápido e esforço baixo para orquestrar e planejar, um modelo capaz para implementar,
o mais forte para revisar e auditar segurança, que é onde um erro passa adiante.
Restringir `tools` tira do contexto de cada subagente as definições de ferramentas
que ele não usa.

| Agente | Modelo | Esforço | Por quê |
|---|---|---|---|
| `orchestrator` | haiku | padrão | só lista pastas e recomenda um comando |
| `todo-planner`, `define-steps`, `define-steps-auto` | sonnet | low | quebrar uma descrição em passos é trabalho estruturado e curto |
| `executor-auto`, `implementer-auto` | sonnet | low | laço de controle: lê relatórios de 6 linhas e faz commits |
| `executor` | sonnet | medium | steps são pequenos e verificáveis |
| `spec-creator`, `spec-creator-auto` | sonnet | medium | critérios de aceite testáveis pedem algum cuidado |
| `implementer` | sonnet | high | a maior parte do trabalho real |
| `perf-scan` | sonnet | high | varredura ampla, achados medidos ou estimados |
| `reviewer` | opus | medium | pega o que o implementer deixou passar; roda menos vezes com o review em lote |
| `security-scan` | opus | high | um falso negativo custa caro |
| `discover`, `design-system` | herda da sessão | herda | entrevistas com você |

Para mudar, edite o frontmatter do agente (`model: inherit` usa o modelo da sessão).
No Codex e no Antigravity, os orquestradores seguem a mesma regra quando a ferramenta
de subagentes permite escolher modelo ou esforço.

### Verificação compacta (`workflow/verify.sh`)

Os agentes nunca rodam `npm run test` direto. O `verify.sh` roda lint, typecheck,
test e build que existirem, imprime uma linha por check e, nas falhas, só as linhas
que importam: erros, testes que falharam, `arquivo:linha` e o resumo. Progresso,
cabeçalhos do npm e stack traces de `node_modules` ficam de fora.

O log completo de cada check fica em `workflow/.verify/<check>.log`, e a falha mostra o
caminho. Quando as linhas impressas não bastam, o agente faz `grep` no log em vez de
rodar o check de novo.

Um check que já passou com o mesmo código não roda de novo: imprime
`ok   test (cached)`. A chave é o conteúdo da árvore de trabalho (arquivos versionados e
não versionados, sem `workflow/` e `node_modules/`), então commitar, mover a task de pasta
ou escrever o resumo não invalida o cache. Na prática, o reviewer quase nunca roda de
novo o que o implementer acabou de verificar, e no fim do `executor-auto` só a suíte de
testes roda de novo (lint, typecheck e build já passaram no último step). Execuções
estreitadas (`--changed`, `-- <arquivo>`) nunca usam o cache, e falhas sempre rodam de
novo. Precisa de git; arquivos ignorados pelo git (como `.env`) não entram na chave, e
para esses casos existe o `--force`. A pasta `workflow/.verify/` se ignora sozinha no git.

```bash
workflow/verify.sh                       # tudo, uma vez antes de avançar o status
workflow/verify.sh --changed test        # só os testes afetados pelas mudanças não commitadas (Jest, Vitest)
workflow/verify.sh test -- src/a.spec.ts # um arquivo de teste enquanto itera
workflow/verify.sh --force               # roda tudo mesmo com cache (e atualiza o cache)
VERIFY_LINES=60 workflow/verify.sh lint  # mais linhas por falha (padrão 30)
VERIFY_CACHE=0 workflow/verify.sh        # desliga o cache
```

### Partida dos workers (`context.sh`, `codebase-map.md`, `queue.sh`)

Cada subagente novo começa sem contexto. Para não gastar uma dúzia de chamadas se
orientando antes da primeira edição:

- `workflow/context.sh <task ou step> [--with skill]` imprime numa única chamada o
  arquivo, as seções de stack, arquitetura, convenções e riscos do `definition.md`, as
  entradas do `project-memory.md`, o mapa do código, um índice dos ADRs (arquivo, status
  e decisão; o agente abre só os que se aplicam), o corpo das skills da linha `**Skills:**`
  e os últimos commits. O implementer e o reviewer pedem `--with test-strategy`, que eles
  sempre usam. Funciona igual no Claude Code, no Codex e no Antigravity.
- `workflow/codebase-map.md` diz onde mora cada coisa e qual arquivo copiar para cada tipo
  de mudança (endpoint novo, teste de integração, migration), em até ~40 linhas. O
  `discover` preenche a partir do código existente, e os workers atualizam quando criam
  ou movem estrutura.
- `workflow/queue.sh tasks|steps` lista a fila: `ready`, `blocked` (manual task pendente
  ou `## Blocked` que precisa de você), `waits` (uma dependência da linha `**Depends:**`
  ainda não terminou) e `interrupted`. Os `-auto` e o `orchestrator` usam essa lista, e um
  item bloqueado nunca abre subagente. Um `## Blocked` sai sozinho da fila de espera quando
  a manual task que ele cita está com Status `done`.
- Os `-auto` rodam o `verify.sh` uma vez antes do primeiro item e passam aos workers as
  falhas que já existiam, para que ninguém perca tempo investigando o que não quebrou.
- Um worker que falha 3 vezes no mesmo check sem progresso para e devolve o item como
  bloqueado, com o que tentou.

## Skills

Skills entram em ação automaticamente quando você mexe no código relacionado. São **ortogonais e componíveis**: skills de arquitetura são agnósticas de framework; skills de framework cobrem só a mecânica e delegam a arquitetura às skills de arquitetura (ex.: "Nest + DDD" carrega as duas, sem conflito).

### Arquitetura (agnósticas de framework)

| Skill | Quando aplica |
|-------|---------------|
| `clean-architecture` | Ao decidir em que camada o código vive e para onde as dependências apontam (entities/use cases/adapters, ports & adapters, Dependency Rule) |
| `ddd-tactical` | Ao modelar o domínio — Entity vs Value Object, Aggregates e invariantes, Repository, Domain Events/Services, Factories |

### Backend

| Skill | Quando aplica |
|-------|---------------|
| `express-backend` | Ao estruturar código Express — routers, ordem de middlewares, controllers finos, logger com request-id |
| `nestjs-backend` | Ao escrever código NestJS — módulos, providers, DI, pipes/guards/interceptors/filters, logging |
| `api-responses` | Ao escrever respostas de endpoints (JS/Node) — retornos human-friendly, sem vazar internals (stack trace, erro de banco, paths, segredos) |
| `api-design` | Ao desenhar o contrato de uma API HTTP — URLs, métodos, status codes, paginação/filtros, versionamento, idempotência, OpenAPI |
| `database-persistence` | Ao mexer na persistência — schema, índices, migrations (expand → contract), repositories com ORM, transações, N+1 |
| `env-config` | Ao adicionar ou ler variáveis de ambiente — módulo de config tipado e validado no boot, `.env.example`, públicas vs server-only |
| `auth` | Ao construir autenticação e autorização: sessão ou JWT, fluxos de senha, verificação e reset, OAuth/OIDC, rotação de refresh token, logout, papéis e checagem de dono num módulo de políticas; prefere uma biblioteca mantida (a `secure-coding` continua sendo a lente) |
| `background-jobs` | Ao criar filas, workers e jobs agendados: BullMQ por padrão, handlers idempotentes, tentativas e dead letters, enfileirar depois do commit (outbox), concorrência e desligamento gracioso |
| `observability` | Ao decidir o que o serviço emite em produção: logs estruturados e níveis, correlation id, liveness e readiness, métricas RED, tracing com OpenTelemetry, rastreamento de erros sem PII, alertas por sintoma |

### Frontend

| Skill | Quando aplica |
|-------|---------------|
| `design-tools` | Ao criar, ajustar ou revisar UI visível: modo da tela (app, landing, docs), hierarquia, tipografia, cor, movimento, estados e copy, com uma lista de vícios de template a recusar e verificação na tela renderizada. Inspirada nas ideias do [impeccable](https://github.com/pbakaus/impeccable) e do [taste-skill](https://github.com/leonxlnx/taste-skill), em versão enxuta, sem entrevista nem dependências |
| `frontend-components` | Ao criar ou alterar UI — reaproveitamento de componentes e adesão aos tokens de `workflow/design.md` (nada hardcoded) |
| `vue-atomic-design` | Ao compor componentes Vue 3 (SFC, `<script setup>`) com Atomic Design |
| `react-atomic-design` | Ao compor componentes React (`.jsx`/`.tsx`) com Atomic Design |
| `nuxt-4-dev` | Ao escrever Nuxt 4 — data fetching, SSR, server routes (Nitro), hidratação |
| `state-management` | Ao decidir onde vive o estado do front — local, URL, cache do servidor ou store; Pinia/Zustand, TanStack Query |

### Testes, segurança, infra e convenções

| Skill | Quando aplica |
|-------|---------------|
| `test-strategy` | Ao decidir quais testes uma mudança precisa: nível (unit, integration, contrato, componente, e2e), casos tirados dos critérios de aceite, teste de regressão que falha antes de cada correção de bug, testes determinísticos; também é a lente do reviewer |
| `testing-jest` | Ao escrever testes com Jest — o que testar e o que mockar por camada (domínio, use case, repo, controller) |
| `secure-coding` | Ao escrever, endurecer ou auditar código sensível (auth, crypto, queries, uploads, redirects, segredos) — threat check antes da feature, seguro por padrão com checklist OWASP/CWE; no modo auditoria só gera relatório |
| `performance` | Ao escrever código com polling, realtime, retries, listas ou I/O em coleções, e ao otimizar ou auditar — push antes de polling, tudo limitado (timeout, paginação, concorrência), Web Vitals, bundle, event loop; mede antes e depois; no modo auditoria só gera relatório |
| `docker-ci` | Ao escrever Dockerfile, docker-compose de dependências de dev e pipelines de CI (GitHub Actions) |
| `adr-decisions` | Ao tomar uma decisão técnica significativa — registra um ADR em `workflow/decisions/` e respeita os já aceitos |
| `commit-pr-conventions` | Ao escrever mensagem de commit ou título/descrição de PR — Conventional Commits + template de PR |
| `content-writer-ptbr` | Ao redigir conteúdo textual em PT-BR (títulos, copy, microcopy) — regras duras de estilo |
| `skill-authoring` | Ao criar ou mudar uma skill: quando vale uma skill, descrição curta com gatilhos, corpo de regras e checklist, "Out of scope" apontando as vizinhas, mesmo arquivo em `.claude/skills/` e `.agents/skills/` |

> Defina o design system com `/design-system` antes de construir o front — o skill
> `frontend-components` lê `workflow/design.md` como fonte única de verdade.

### Economia de tokens

A descrição de cada skill fica no contexto o tempo todo, inclusive em cada subagente. O corpo só carrega quando a skill dispara. Por isso:

- descrições curtas (até 350 caracteres), só com o que a skill faz e os gatilhos; as fronteiras com outras skills ficam na seção "Out of scope" do corpo;
- o corpo traz regras, escolhas padrão do projeto e checklist, não teoria que o modelo já conhece;
- `CLAUDE.md`, `GEMINI.md` e `.agents/rules/rules.md` são curtos e não repetem as tabelas deste README;
- cada agente do Claude Code tem modelo, esforço e ferramentas próprios (tabela em [Agentes](#modelo-esforço-e-ferramentas-de-cada-agente-claude-code)): orquestrar e planejar não paga o preço de implementar ou revisar;
- os workers começam com uma chamada a `workflow/context.sh`, partem do `codebase-map.md` em vez de explorar o projeto, leem só o que a mudança pede (`grep -n` e depois trechos) e verificam com `workflow/verify.sh`, estreitado com `--changed` ou um arquivo enquanto iteram e completo uma vez no fim;
- o `verify.sh` não repete check que já passou com o mesmo código e guarda o log completo em arquivo, então ninguém roda um check de novo só para ver mais linhas;
- o `definition.md` fica abaixo de ~100 linhas, porque todo agente o lê;
- `.claude/skills/` e `.agents/skills/` têm conteúdo idêntico, e os agentes de `.claude/agents/` têm o mesmo corpo das skills de pipeline, salvo as que mudam de propósito por harness.

No pipeline de tasks:

- a spec não planeja a implementação (sem tabela de arquivos nem lista de passos), então o código é explorado uma vez, pelo implementer;
- a rejeição não cria uma task nova: a correção acontece no mesmo arquivo e, no review imediato, nos mesmos subagentes, que já têm o contexto;
- tasks de baixo risco são revisadas em lote, com uma única carga de contexto e um único `verify.sh` por lote, que costuma sair do cache;
- sem commits de movimentação de arquivo: um commit por task, mais um por lote revisado.

No pipeline de steps:

- o status é a pasta, sem campo `Status` para editar a cada movimento;
- o `queue.sh` descarta os steps bloqueados ou à espera antes de abrir subagente, e um mesmo executor atende até 4 steps seguidos;
- cada step roda só os testes afetados (`--changed`), e a suíte completa roda uma vez no fim da execução;
- o executor responde em 6 linhas fixas, e o `executor-auto` faz o commit sem reler o step;
- o `project-memory.md` tem uma linha por entrada, com limite de ~60 entradas, porque todo agente o lê.

Os testes em `tests/test_skills.py` garantem essas regras.

## Fluxo típico

### Pipeline de tasks

```bash
# 1. Definir o projeto (uma vez)
/discover

# 2. Criar uma task
/spec-creator adicionar login com email e senha

# 3a. Deixar rodar a fila: implementa, revisa e faz um commit por task
/implementer-auto

# 3b. Ou uma task por vez, sem commit (você commita depois do review)
/implementer workflow/tasks/todo/01-add-login.md
/reviewer workflow/tasks/to-review/01-add-login.md

# Revisar tudo o que está em to-review/ de uma vez
/reviewer
```

### Pipeline de steps

```bash
# 1. Gerar um todo.md a partir de uma descrição
/todo-planner criar um app nuxt

# 2. Expandir a lista de tarefas em steps
/define-steps-auto workflow/todos/01-criar-app-nuxt-todo.md

# 3a. Executar um step manualmente
/executor workflow/steps/todo/01-init-project.md

# 3b. Ou executar tudo de uma vez (com commits)
/executor-auto
```

## Verificar o instalador

Os testes usam projetos temporários e exigem Python 3 e Git (os de `verify.sh` também
usam Node e npm e são pulados sem eles):

```bash
bash -n setup.sh
python3 -B -m unittest discover -s tests -v
```
