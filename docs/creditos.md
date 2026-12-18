# Créditos e referências

Tudo o que o Repouso usou como base, referência ou ideia, com o link no GitHub (ou no site do projeto). Voltar ao [README](../README.md).

## Plugins e serviços de referência

O Repouso conversa com estes projetos e segue o jeito deles. Não traz código de nenhum: lê os arquivos que eles gravam ou chama as ações públicas deles, e nunca muda as configurações de outro plugin.

**Base**

- [KOReader](https://github.com/koreader/koreader): o leitor onde o Repouso roda (widgets, tela de descanso, Armazenamento em nuvem, rede).
- [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin): o parâmetro visual (janelas, ícones, ações rápidas) e a lista "Quero ler" das sugestões. O Repouso convive com ele sem interferir.

**Tarefas e notas**

- [Obsidian](https://obsidian.md): o cofre de notas (nota do dia, página Notas, notícias salvas).
- [TaskNotes](https://github.com/callumalpass/tasknotes) (plugin do Obsidian): o formato das tarefas (uma nota por tarefa) e a configuração dele (pasta, campos, status).
- [Mindwtr](https://github.com/dongdongbh/Mindwtr): as tarefas pelo WebDAV (foco, prazos, projetos). A seção Por vir segue a regra de `getUpcomingDeferredTasks` (`packages/core/src/task-utils.ts`).
- [Koofr](https://koofr.eu): o servidor WebDAV usado como exemplo para sincronizar o cofre (qualquer WebDAV serve).

**Plugins do KOReader lidos pelo Repouso**

- [Tomedown](https://github.com/imanubdesigner/tomedown.koplugin): grifos e anotações da nota do livro.
- [RSS Reader](https://github.com/omer-faruq/rssreader.koplugin): os grupos de feeds das notícias.
- [Page Scrubber](https://github.com/lautaroelkin/page_scrubber.koplugin): os grifos para revisar hoje (modo Estudo).
- X-Ray, os que se instalam como `xray` ([ultimatejimmy/xray.koplugin](https://github.com/ultimatejimmy/xray.koplugin), [0zd3m1r/koreader-xray-plugin](https://github.com/0zd3m1r/koreader-xray-plugin)), e o [Offline X-Ray](https://github.com/lambda3141/offlinexray.koplugin): os personagens do capítulo.
- [Reading Insights](https://github.com/peterboda236/readinginsights.koplugin): a meta do ano e as janelas de estatísticas.
- [AI Assistant](https://github.com/omer-faruq/assistant.koplugin): o resumo do que já foi lido.

**Usados como parâmetro de comportamento**

- [SuspendHack](https://github.com/shezik/SuspendHack): a forma de manter a tela de descanso no Kindle sem o framework.
- [Customisable Sleep Screen](https://github.com/pxlflux/customisablesleepscreen.koplugin): o Diagnóstico avisa quando os dois disputam a tela de descanso.

**Ideias de outros plugins aplicadas no Repouso (7.1)**

O Repouso não traz código destes projetos: só a ideia, escrita de novo e adaptada ao Kindle.

- [QuickRSS](https://github.com/qewer33/quickrss.koplugin): a limpeza automática das notícias (limite de notícias por feed, validade e textos órfãos apagados depois de cada busca).
- [E-Ink Feeder](https://github.com/indicreader/feedreader.koplugin): a limpeza das notícias antigas e o "Daily Digest", que inspirou o **Jornal do dia** (as notícias num arquivo aberto no leitor do KOReader).
- [Deckle](https://github.com/CasaVargas/deckle): o jornal matinal montado com as notícias do dia, outra referência do **Jornal do dia**.
- [Fleeting Notes](https://github.com/monch1962/fleeting-notes.koplugin): o salvamento automático enquanto digita (aqui, um rascunho local alguns segundos depois de parar de digitar), o botão **Salvar e nova** e a barra de botões de Markdown no editor.

**Ideias de outros plugins aplicadas no Repouso (7.2: cofre do Obsidian)**

- [gitnotes.koplugin](https://github.com/artengin/gitnotes.koplugin): a ordem para achar a nota de uma [[ligação]] (caminho exato, mesma pasta, caminho mais curto), as caixas "- [ ]" que se marcam com um toque e a lista de títulos da nota.
- [markdownreader.koplugin](https://github.com/denialbb/markdownreader.koplugin): o sumário pelos títulos (#) da nota.
- [obsidian-sync.koplugin](https://github.com/right9code/obsidian-sync.koplugin): o cofre do Obsidian pelo WebDAV no KOReader, referência para o navegador do cofre.
- [RemoteLibrary.koplugin](https://github.com/dani84bs/RemoteLibrary.koplugin): navegar sem rede pela cópia guardada (aqui, a cópia do cofre no Kindle).
- [KOReader](https://github.com/koreader/koreader) (navegador de arquivos): o caminho no alto e o "subir" que volta à página onde você estava.
- [Quick Switcher++](https://github.com/darlal/obsidian-switcher-plus) e [Another Quick Switcher](https://github.com/tadashi-aikawa/obsidian-another-quick-switcher) (plugins do Obsidian): a busca pelo nome com as notas abertas há pouco e as fixadas no alto.
- Notas diárias e Modelos (plugins do próprio Obsidian): a nota do dia com o modelo escolhido.
- [KOReader](https://github.com/koreader/koreader) (TextViewer e TextBoxWidget): o toque longo que seleciona palavras no texto (7.4), nas notícias e nas notas.
- [Deckle](https://github.com/CasaVargas/deckle) (jornal para e-readers feito a partir de RSS): as figuras das notícias com a legenda do `<figcaption>` ou o texto alternativo, o limite de tamanho antes de abrir a imagem e a figura que some sem quebrar o texto (7.4). O Repouso não guarda as imagens: baixa para a memória só a que você toca.
- [KOReader](https://github.com/koreader/koreader) (`DocSettings` e `ReadHistory`): a capa personalizada ao lado do arquivo (a mesma do menu "Capa do livro") e a retirada de um arquivo do histórico, usadas no **Jornal do dia** (7.4.2). As estatísticas de leitura (`statistics.koplugin`) ficam desligadas só na janela do jornal.
- [Dataview](https://github.com/blacksmithgu/obsidian-dataview) (plugin do Obsidian): a linguagem das consultas `LIST`/`TABLE` com `FROM`, `WHERE`, `SORT` e `LIMIT`, e os campos `campo:: valor` e `file.*` (7.5). O Repouso tem a sua própria versão simples, só para ler, e não roda `dataviewjs`.
- [Obsidian Bases](https://help.obsidian.md/bases/syntax) (recurso do próprio Obsidian): o formato dos arquivos `.base` (filtros, fórmulas, vistas tabela e cartões) (7.5), lido pelo Repouso sem gravar nada.
- [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin) (plugin do KOReader): o evento `SimpleUIGoHomescreen`, usado para voltar à tela inicial ao fechar o Jornal do dia (7.5). O código foi lido, não executado.
- [KOReader](https://github.com/koreader/koreader) (`ReaderDictionary` e `Translator`): **Dicionário** e **Traduzir** na seleção de texto (7.5), como no TextViewer do KOReader.
- [KOReader](https://github.com/koreader/koreader) (`ScreenSaverWidget` e `RenderImage`): a tela de descanso marcada como modal para ficar acima das janelas, e `scaleBlitBuffer` para reduzir uma figura sem distorcer (7.5.1).
- [KOReader](https://github.com/koreader/koreader) (`ReaderHighlight:removeFromHighlightDialog`): o botão Destacar tirado da seleção só na janela do Jornal do dia (7.5.2).
- Formatos [PNG](https://www.w3.org/TR/png/), [JPEG](https://www.w3.org/Graphics/JPEG/itu-t81.pdf), [GIF](https://www.w3.org/Graphics/GIF/spec-gif89a.txt) e [WebP](https://developers.google.com/speed/webp/docs/riff_container): a largura e a altura lidas do cabeçalho de cada imagem (7.5.1).

**Dados**

- [Open-Meteo](https://open-meteo.com) (sem chave) e [Pirate Weather](https://pirateweather.net) (com a sua chave): o clima.
- Calendários em iCalendar (.ics), de qualquer serviço que publique um endereço.

## Créditos

Ícones: [Solar Icons](https://icon-sets.iconify.design/solar/), de 480 Design, sob a licença [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Os SVGs em `icons/` foram ajustados (cor preta e traço mais grosso para o e-ink).
