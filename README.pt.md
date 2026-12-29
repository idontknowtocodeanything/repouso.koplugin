<p align="center"><img src="docs/icon.svg" width="112" alt="Ícone do Repouso: um leitor com uma lua na tela"></p>
<h1 align="center">Repouso</h1>
<p align="center">Tela de descanso e painel do dia para o <a href="https://github.com/koreader/koreader">KOReader</a>, feitos para e-ink.</p>
<p align="center"><a href="README.md">English</a> · <b>Português</b></p>

| Tela de descanso | Painel | Notícias |
|---|---|---|
| ![Data, clima, tarefas, agenda e capas de livros](docs/pt/sleep-covers.png) | ![Relógio, clima, agenda, livros e as abas embaixo](docs/pt/panel.png) | ![Manchetes separadas por dia](docs/pt/news.png) |

*Imagens com dados inventados.*

## O que faz

- **Bloqueado**, o Kindle mostra a data, o clima, a agenda e o livro em leitura, numa tela parada.
- **Quando você pede**, o painel abre com as abas Hoje, Semana, Tarefas, Notas e Notícias.

O que dá para pôr nelas:

- **Agenda:** calendários `.ics` e CalDAV, feriados, lembretes
- **Clima:** agora, as próximas horas e os próximos dias
- **Tarefas:** do Mindwtr ou do TaskNotes, também sem internet
- **Notas:** digitadas e à mão, no Kindle ou no seu cofre do Obsidian
- **Notícias:** os seus feeds, guardados para ler sem internet
- **Livros:** leitura atual, sugestões, metas e grifos
- **Mais:** relógio de mesa com Pomodoro, receitas enviadas do celular, jogos; cada um também pode ser uma aba

Tudo é opcional. A interface está em português, inglês e espanhol; só o texto do relatório de diagnóstico ainda está apenas em português.

## Instalação

**Você precisa** de um KOReader recente num aparelho com toque. O Repouso é feito e ajustado para o Kindle Basic 3 (600×800); outros aparelhos não foram testados. Em Kindles com propaganda, o sistema mostra o anúncio no lugar da tela de descanso; o painel funciona.

1. Baixe `repouso.koplugin-X.Y.zip` em [Releases](../../releases/latest) e descompacte. (Ou use **Code › Download ZIP** e renomeie a pasta.) A pasta tem de se chamar `repouso.koplugin`.
2. Copie-a para `koreader/plugins/` no aparelho.
3. Reinicie o KOReader.

### Primeira configuração

1. Abra **Ferramentas › Repouso (dashboard) › Configuração guiada…**
2. Faça só os passos que usa: cidade, calendário, tarefas, notas.
3. Toque em **Abrir o painel**. A tela de descanso aparece no próximo bloqueio.

### Atualização

**Repouso › Atualização e ajuda › Procurar atualização**. Só o que mudou é baixado, e a versão anterior fica guardada, para você poder voltar. Os seus dados não são tocados. O que mudou em cada versão está em [Releases](../../releases).

Todo o resto está no **[manual](docs/manual.pt.md)**.

## Integrações

| Funciona com | O que o Repouso faz | |
|---|---|---|
| [KOReader](https://github.com/koreader/koreader) | roda dentro dele, desenha a tela de descanso, lê livros, grifos e estatísticas | necessário |
| [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin) | guarda as notas à mão num caderno em comum | opcional |
| [Page Scrubber](https://github.com/lautaroelkin/page_scrubber.koplugin) | conta os grifos para revisar e abre o Estudar | opcional |
| X-Ray ([1](https://github.com/ultimatejimmy/xray.koplugin), [2](https://github.com/0zd3m1r/koreader-xray-plugin)) e [Offline X-Ray](https://github.com/lambda3141/offlinexray.koplugin) | mostra os personagens do capítulo, sem spoiler | opcional |
| [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin) | acrescenta ações rápidas, conta os dias seguidos de leitura como ele | opcional |
| [Bookshelf](https://github.com/AndyHazz/bookshelf.koplugin) | acrescenta os cartões do Repouso | opcional |
| [Storefront](https://github.com/ultimatejimmy/storefront.koplugin) | abre a loja dele em Jogos, divide a fila de memória | opcional |
| [Tomedown](https://github.com/imanubdesigner/tomedown.koplugin) | mostra os grifos exportados do livro (só leitura) | opcional |
| [RSS Reader](https://github.com/omer-faruq/rssreader.koplugin) | usa a lista de feeds (só leitura) | opcional |
| [AI Assistant](https://github.com/omer-faruq/assistant.koplugin) | abre o resumo dele | opcional |
| [Mindwtr](https://github.com/dongdongbh/Mindwtr) (WebDAV) | mostra, cria, edita e conclui tarefas | opcional |
| [Obsidian](https://obsidian.md) (WebDAV) | sincroniza notas e, em conflito, guarda as duas cópias | opcional |
| [TaskNotes](https://github.com/callumalpass/tasknotes) | mostra, cria e conclui tarefas | opcional |
| CalDAV e `.ics` | mostra eventos (só leitura) | opcional |

## Bateria, privacidade e segurança

- **Bateria:** bloqueado, o Repouso não usa a rede. A tela é desenhada uma vez, com o que foi preparado com o aparelho acordado. Os downloads automáticos só acontecem com o Wi-Fi já ligado.
- **Com quem ele fala:** só os serviços que você configurou, os sites ligados aos seus feeds e receitas, e o GitHub, para atualizações.
- **Senhas:** as do WebDAV ficam no Armazenamento em nuvem do KOReader. Uma digitada à mão para o Mindwtr é gravada como texto simples no aparelho. Os registros, os relatórios e as configurações exportadas não as levam.
- **Conexões:** um redirecionamento nunca leva a senha a outro servidor, nem de HTTPS para HTTP. Se o certificado de um servidor não confere, o Repouso pergunta antes de mandar a senha. A resposta vale para aquele servidor e aquele certificado; se ele mudar, pergunta de novo. Em segundo plano, não envia nem pergunta.
- **Atualizações:** vêm deste repositório, todas de um mesmo commit, e cada arquivo é conferido com o hash do Git quando o GitHub o informa.
- **Pelo celular** (receitas e endereços de calendário): só funciona com a janela do código aberta, na rede particular, num endereço sorteado. É HTTP simples: use um Wi-Fi de confiança.

O arquivo de configurações exportado pode ter endereços secretos de calendário e a chave do clima: não o compartilhe.

## Como o código funciona

Lua puro (LuaJIT) sobre as APIs do próprio KOReader: telas, gestos, rede, estatísticas em SQLite. Não há mais nada para instalar nem compilar.

| Caminho | O que tem |
|---|---|
| `main.lua` | a entrada: registra o menu, os gestos e os eventos |
| `carregar.lua` | acha os módulos em `lib/` |
| `lib/` | todos os módulos, com nome `repouso_*.lua` (grupos abaixo) |
| `bookshelf_modules/` | os cartões que o Bookshelf carrega |
| `icons/` | ícones em SVG |
| `exemplo/` | arquivos de exemplo e a lista de reserva de certificados |
| `tests/` | testes, que rodam fora do aparelho |

| Grupo em `lib/` | Módulos principais |
|---|---|
| Tela de descanso | `lock` (assume a proteção de tela, com um modo seguro), `warm` (prepara antes), `autolock` (escolhe o modelo) |
| Desenho | `view` e `view_*` (um por parte ou modelo), `style` (medidas), `popup` |
| Painel | `screen`, `panels` e `panels_*` (um por janela), `actions` |
| Dados | `context` (junta o que cada tela mostra), `calendarstore`, `icsparser`, `caldav`, `weather`, `rss`, `mindwtr*`, `tasknotes` |
| Notas | `vault*` (sincronização, busca e ligações do Obsidian), `handnote*` (escrita à mão) |
| Livros | `bookadvisor`, `reading`, `extras` (estatísticas) |
| Rede | `sync` (o que baixar e quando), `bg` (processo separado), `http`, `tls` |
| Extras | `stand*` (relógio de mesa), `recipe*`, `game*`, `sudoku`, `schulte` |
| Manutenção | `store` (configurações), `safe` (proteção contra erros), `diag`, `updater`, `i18n*` (traduções) |

**O caminho dos dados**

```text
acordado, com Wi-Fi      acordado                  ao bloquear
baixar num          →    guardar no cache     →    desenhar só o
processo separado        e preparar a tela         que já está pronto
(a tela fica livre)      de descanso
```

Um download que falha mantém os dados de antes. Um erro no desenho leva a uma tela mais simples, para o aparelho sempre conseguir bloquear.

**Os testes** rodam no computador, com LuaJIT e luafilesystem, e um KOReader de mentira:

```sh
luajit tests/run_all.lua                # todos
luajit tests/run_all.lua test_ics       # um arquivo
KOREADER_SRC=~/koreader luajit tests/run_all.lua test_koreader_api
luajit tests/check_plugins.lua PASTA [KOREADER]
```

A terceira linha confere se as funções do KOReader que o Repouso usa ainda existem no código dele. A quarta faz o mesmo com cópias dos plugins integrados. O GitHub Actions roda os testes a cada mudança, em três fusos horários, e uma vez por semana com o KOReader estável mais novo.

Os comentários e as mensagens de commit estão em inglês. Os textos-base das telas e alguns nomes de arquivo continuam em português: a atualização e as instalações existentes dependem deles.

## Créditos e referências

Segundo as notas nos arquivos do código, **nenhum código de terceiros foi copiado**. Os únicos trabalhos de fora incluídos são parte dos ícones e uma lista de certificados públicos.

- **Arte usada:** [Solar Icons](https://icon-sets.iconify.design/solar/), de 480 Design, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), ajustados para o e-ink. Os outros ícones foram desenhados para o Repouso.
- **Raízes públicas de reserva** (`exemplo/raizes-https.pem`): [certifi](https://github.com/certifi/python-certifi) 2026.10.18, a lista de certificados da Mozilla, licença MPL 2.0, sem alterar os certificados.
- **Base:** [KOReader](https://github.com/koreader/koreader) e, por meio dele, [LuaSec](https://github.com/lunarmodules/luasec) e [LuaSocket](https://github.com/lunarmodules/luasocket).
- **Ideias para o desenho:** [EinkDashboard](https://einkdashboard.com) (faixas, relógios, calendário, Sudoku, Tabela de Schulte), [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin) (janelas, contagem de leitura), [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin), de Emir Devlet Ertörer, MIT (barra, toque direto, zoom, receber por código).
- **Dados:** [Open-Meteo](https://open-meteo.com) (CC BY 4.0) e [Pirate Weather](https://pirateweather.net).
- **Receitas:** [schema.org/Recipe](https://schema.org/Recipe), [recipe-scrapers](https://github.com/hhursev/recipe-scrapers), [HTTP Shortcuts](https://github.com/Waboodoo/HTTP-Shortcuts) e [Koofr](https://app.koofr.net/help/webdav).

A lista completa, com cada projeto, autor e licença, está em [docs/credits.pt.md](docs/credits.pt.md).

## Contribuir

Achou um problema? Abra uma [issue](../../issues) com a versão, o aparelho e o que você fez.
**Testes e diagnóstico › Salvar relatório** grava um arquivo sem senhas; leia antes de anexar.
Para código, rode os testes, mantenha cada mudança pequena e não use a rede com o aparelho bloqueado.

## Licença

[GNU AGPL v3.0](LICENSE) ou posterior, da mesma família da licença do KOReader. Duas partes mantêm a própria licença: os ícones Solar, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), e a lista de certificados `exemplo/raizes-https.pem`, [MPL 2.0](https://www.mozilla.org/MPL/2.0/).
