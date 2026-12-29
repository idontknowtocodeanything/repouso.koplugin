<p align="center"><img src="docs/icon.svg" width="112" alt="Ícone do Repouso: um leitor com uma lua na tela"></p>
<h1 align="center">Repouso</h1>
<p align="center">O seu dia na tela do Kindle: agenda, clima, tarefas, notícias e livros,<br>com o aparelho bloqueado ou num painel que você abre.</p>
<p align="center">Um plugin (extensão) gratuito para o <a href="https://github.com/koreader/koreader">KOReader</a>, o aplicativo de leitura.</p>
<p align="center"><a href="README.md">English</a> · <b>Português</b></p>
<p align="center"><a href="#serve-para-o-meu-aparelho">Serve para mim?</a> · <a href="#instalação">Instalar</a> · <a href="#primeiros-passos">Primeiros passos</a> · <a href="#atualização">Atualizar</a> · <a href="#ajuda">Ajuda</a> · <a href="docs/manual.pt.md">Manual</a></p>

## O que faz

- **Tela de descanso:** com o Kindle bloqueado, mostra a data, o clima, a agenda e o livro que você está lendo. Fica parada até você desbloquear.
- **Painel:** abre quando você pede, com as abas Hoje, Semana, Tarefas, Notas e Notícias.

| Tela de descanso | Painel | Notícias |
|---|---|---|
| ![Kindle bloqueado: a data, 24 graus, quatro tarefas, dois compromissos e as capas do livro atual e do próximo](docs/pt/sleep-covers.png) | ![Página Hoje do painel: relógio, clima, tarefas, agenda, dois livros e a barra de abas embaixo](docs/pt/panel.png) | ![Aba Notícias: uma manchete com resumo no alto e as outras separadas por dia](docs/pt/news.png) |

*Imagens com dados inventados.*

Tudo é opcional. Você escolhe o que usar:

- **Agenda:** o Google Agenda e outros calendários, feriados e lembretes
- **Clima:** agora, as próximas horas e os próximos dias
- **Tarefas:** dos aplicativos Mindwtr ou TaskNotes, também sem internet
- **Notas:** digitadas no Kindle ou vindas do Obsidian; à mão, com o plugin [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin)
- **Notícias:** dos sites que você escolher, guardadas para ler sem internet
- **Livros:** leitura atual, sugestões, metas e grifos
- **E mais:** relógio de mesa com Pomodoro (tempo de foco e pausa), receitas enviadas do celular e jogos

A interface está em português, inglês e espanhol. Só o relatório de diagnóstico está apenas em português.

## Serve para o meu aparelho?

- **O KOReader já precisa estar instalado**, numa versão recente. No Kindle, isso exige antes o desbloqueio do sistema (*jailbreak*): veja o [guia de instalação do KOReader no Kindle](https://github.com/koreader/koreader/wiki/Installation-on-Kindle-devices) (em inglês).
- **A tela precisa ser de toque.** O Repouso é feito e ajustado para o Kindle Basic 3; outros aparelhos não foram testados.
- **Kindle com propaganda:** o anúncio aparece no lugar da tela de descanso. O painel funciona.

## Instalação

Você precisa de um computador e do cabo USB.

1. Abra a [página de downloads](../../releases/latest) e baixe o arquivo `repouso.koplugin-….zip`.
2. Descompacte o arquivo. A pasta que aparece tem de se chamar `repouso.koplugin`.
3. Ligue o Kindle ao computador e copie essa pasta para dentro de `koreader/plugins`.
4. Desconecte o Kindle com segurança, feche o KOReader e abra de novo.

O download pode ser de uma versão anterior à mais nova: depois de instalar, [procure atualização](#atualização).

## Primeiros passos

1. No KOReader, toque no alto da tela para abrir o menu e vá em **Ferramentas › Repouso (dashboard) › Configuração guiada…**
2. Faça só os passos que quiser: cidade do clima, calendário do Google e tarefas do Mindwtr.
3. Toque em **Abrir o painel**. Para ver a tela de descanso, bloqueie o Kindle.

Depois, dentro do painel:

- **Mais › Modelos** muda o que aparece no painel e na tela de descanso.
- **Mais › Ajustes do painel** muda a aba aberta. Em **Abas**, você escolhe a ordem e pode pôr Receitas, Jogos e Relógio de mesa na barra.
- **Notas à mão:** instale o Ink Away. Você escreve no caderno "Notas do Repouso" dele, e as páginas aparecem também no Repouso. Sem o Ink Away, um aviso explica o que falta.

O **[manual](docs/manual.pt.md)** explica cada parte: Google Agenda, Obsidian, notícias, receitas e o resto.

## Atualização

1. Com o Wi-Fi ligado, abra **Repouso (dashboard) › Atualização e ajuda › Procurar atualização**.
2. Quando terminar, reinicie o KOReader.

As suas configurações, calendários e notas não são tocados. Se algo não agradar, **Voltar à versão anterior**, no mesmo lugar, desfaz a troca, sem internet. Veja [o que mudou nas últimas versões](NOVIDADES.md) (em inglês).

## Ajuda

| O que acontece | O que fazer |
|---|---|
| Algo não atualiza | **Atualização e ajuda › Testar configuração** diz o que falhou e como resolver |
| Aparece um anúncio no lugar da tela de descanso | é o Kindle com propaganda; use o painel |
| Quer só o painel | desligue **Usar como tela de descanso**, em **Modelo da tela de descanso** |
| O KOReader não abre depois de atualizar | pelo cabo, apague `koreader/plugins/repouso.koplugin` e instale de novo |

Há mais soluções em [Problemas, no manual](docs/manual.pt.md#16-problemas).

**Não resolveu?** [Conte o problema aqui](../../issues) (é preciso uma conta no GitHub), com a versão do Repouso, o aparelho e o que você fez. Se puder, anexe o relatório de **Atualização e ajuda › Testes e diagnóstico › Salvar relatório**. Ele não leva senhas, mas leia antes de anexar: a página é pública.

## Funciona com

Só o KOReader é necessário. O resto é opcional: instale apenas o que já usa ou quer usar.

| Funciona com | O que o Repouso faz |
|---|---|
| [KOReader](https://github.com/koreader/koreader) | **necessário**: o Repouso roda dentro dele, desenha a tela de descanso, lê livros, grifos e estatísticas |
| [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin) | escreve e guarda as notas à mão, no caderno "Notas do Repouso"; o Repouso as mostra |
| [Page Scrubber](https://github.com/lautaroelkin/page_scrubber.koplugin) | conta os grifos para revisar e abre o Estudar |
| X-Ray ([1](https://github.com/ultimatejimmy/xray.koplugin), [2](https://github.com/0zd3m1r/koreader-xray-plugin)) e [Offline X-Ray](https://github.com/lambda3141/offlinexray.koplugin) | mostra os personagens do capítulo, sem spoiler |
| [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin) | acrescenta ações rápidas, conta os dias seguidos de leitura como ele |
| [Bookshelf](https://github.com/AndyHazz/bookshelf.koplugin) | acrescenta os cartões do Repouso |
| [Storefront](https://github.com/ultimatejimmy/storefront.koplugin) | abre a loja dele em Jogos, divide a fila de memória |
| [Tomedown](https://github.com/imanubdesigner/tomedown.koplugin) | mostra os grifos exportados do livro (só leitura) |
| [RSS Reader](https://github.com/omer-faruq/rssreader.koplugin) | usa a lista de sites de notícias (só leitura) |
| [AI Assistant](https://github.com/omer-faruq/assistant.koplugin) | abre o resumo dele |
| [Mindwtr](https://github.com/dongdongbh/Mindwtr) (WebDAV) | mostra, cria, edita e conclui tarefas |
| [Obsidian](https://obsidian.md) (WebDAV) | sincroniza notas e, em conflito, guarda as duas cópias |
| [TaskNotes](https://github.com/callumalpass/tasknotes) | mostra, cria e conclui tarefas |
| Calendários CalDAV e arquivos `.ics` | mostra eventos (só leitura) |

**WebDAV** é um jeito de guardar arquivos na internet, oferecido por serviços como o Koofr e o Nextcloud. **CalDAV** é o equivalente para calendários, e **`.ics`** é um arquivo de calendário.

## Bateria, privacidade e segurança

- **Bateria:** bloqueado, o Repouso não usa a internet; mostra o que preparou antes. Os downloads automáticos só acontecem com o Wi-Fi já ligado.
- **Com quem ele fala:** só os serviços que você configurou, os sites ligados às suas notícias e receitas, e o GitHub, para atualizações.
- **Senhas:** as do WebDAV ficam no Armazenamento em nuvem do KOReader. Uma digitada à mão para o Mindwtr fica no aparelho sem proteção (texto simples). Os registros, os relatórios e as configurações exportadas não levam senhas.
- **Configurações exportadas:** o arquivo pode ter endereços secretos de calendário e a chave do clima. Não o compartilhe.
- **Conexões:** se a identidade de um servidor (o certificado) não confere, o Repouso pergunta antes de mandar a senha. A resposta vale só para aquele servidor e aquele certificado; se ele mudar, pergunta de novo. Em segundo plano, não envia nem pergunta. A senha nunca é repassada a outro servidor nem a uma conexão sem proteção (de HTTPS para HTTP).
- **Pelo celular** (receitas e endereços de calendário): só funciona com a janela do código aberta, na sua rede, num endereço sorteado. A conexão não é cifrada: use um Wi-Fi de confiança.
- **Atualizações:** vêm deste repositório, todas de uma mesma versão do código, e cada arquivo é conferido quando o GitHub informa a assinatura dele (hash do Git).

## Créditos e referências

Segundo as notas nos arquivos do código, **nenhum código de terceiros foi copiado**. Os únicos trabalhos de fora incluídos são parte dos ícones e uma lista de certificados públicos.

- **Arte usada:** [Solar Icons](https://icon-sets.iconify.design/solar/), de 480 Design, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), ajustados para o e-ink. Os outros ícones foram desenhados para o Repouso.
- **Raízes públicas de reserva** (`exemplo/raizes-https.pem`): [certifi](https://github.com/certifi/python-certifi) 2026.10.18, a lista de certificados da Mozilla, licença MPL 2.0, sem alterar os certificados.
- **Base:** [KOReader](https://github.com/koreader/koreader) e, por meio dele, [LuaSec](https://github.com/lunarmodules/luasec) e [LuaSocket](https://github.com/lunarmodules/luasocket).
- **Ideias para o desenho:** [EinkDashboard](https://einkdashboard.com) (faixas, relógios, calendário, Sudoku, Tabela de Schulte), [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin) (janelas, contagem de leitura), [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin), de Emir Devlet Ertörer, MIT (formato dos cadernos, receber por código).
- **Dados:** [Open-Meteo](https://open-meteo.com) (CC BY 4.0) e [Pirate Weather](https://pirateweather.net).
- **Receitas:** [schema.org/Recipe](https://schema.org/Recipe), [recipe-scrapers](https://github.com/hhursev/recipe-scrapers), [HTTP Shortcuts](https://github.com/Waboodoo/HTTP-Shortcuts) e [Koofr](https://app.koofr.net/help/webdav).

A lista completa, com cada projeto, autor e licença, está em [docs/credits.pt.md](docs/credits.pt.md).

## Para quem programa

<details>
<summary>Como o código funciona, testes e como contribuir</summary>

### Como o código funciona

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
| Notas | `vault*` (sincronização, busca e ligações do Obsidian), `handnote*` (notas à mão, do Ink Away) |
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

### Contribuir

Rode os testes, mantenha cada mudança pequena e não use a rede com o aparelho bloqueado.

</details>

## Licença

[GNU AGPL v3.0](LICENSE) ou posterior, da mesma família da licença do KOReader. Duas partes mantêm a própria licença: os ícones Solar, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), e a lista de certificados `exemplo/raizes-https.pem`, [MPL 2.0](https://www.mozilla.org/MPL/2.0/).
