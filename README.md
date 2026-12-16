# Repouso — painel e tela de descanso para KOReader

Plugin para KOReader com o seu dia num relance: hora, agenda, clima, tarefas e livros. Tem dois usos:

- **Painel**: você abre quando quiser (menu, gesto ou ação rápida do SimpleUI). Fica acordado, com o relógio andando e toques para ver agenda, clima e tarefas.
- **Tela de descanso**: aparece sozinha quando o Kindle bloqueia, no lugar da imagem do KOReader.

O **modo** escolhido (Completo, Leitura, Agenda, Almanaque, Capa, Calmo ou Automático, que muda com a hora do dia) decide o que aparece em cada um. Pensado para o **Kindle Basic 3** (600×800), funciona em outros aparelhos com KOReader. Tudo em português, sem conta nem servidor próprio.

## Recursos

- **Relógio e data** por extenso; na tela de descanso, "bloqueado às 21:47"
- **Agenda** de calendários `.ics` (arquivos ou URLs, como o endereço iCal secreto do Google Agenda), com feriados nacionais, lembrete "Em 10 min · Reunião" e resumo "3 eventos hoje · próximo 14:00"
- **Clima** atual, gráfico das próximas 12 horas, previsão de vários dias, avisos de calor, frio e UV (Open-Meteo, sem chave; ou Pirate Weather)
- **Tarefas do TaskNotes** (Obsidian): para hoje, próximas e sem data, nova tarefa e Feita, com o texto da nota em Markdown, pela cópia do cofre
- **Tarefas do Mindwtr** (WebDAV): foco, prazos de hoje, listas e projetos; marcar como feita, adiar para amanhã e criar tarefa rápida, também sem Wi-Fi (vai quando conectar)
- **Livros**: o que você está lendo, com capa e progresso, e sugestões das próximas leituras (lista "Quero ler" do SimpleUI ou do histórico)
- **Estatísticas de leitura**: a semana em barras no painel (ou cartões: hoje, média diária e sequência), meta diária e tempo para terminar o livro; na tela de descanso, só se você ligar
- **Resumo da manhã** com o dia em letras grandes
- **Janelas de toque**: clima, agenda, evento, tarefa, projetos e leitura da semana, também a partir da tela de descanso
- **Temas** claro, escuro, automático pelo horário ou pelo pôr do sol
- **Faixa da semana** e **mês inteiro** num toque no relógio
- **Modos** que decidem o que aparece: um para o painel e outro para a tela de descanso; o **Automático** troca de modo conforme a parte do dia (Calmo de madrugada, Agenda de manhã, Completo à tarde, Leitura à noite)
- **Painel com páginas** (Hoje, Semana, Tarefas, Notícias) e **modelos da tela de descanso** (Completa, Leitura, Capa em tamanho grande, Mínima, Grifo do dia e **Almanaque**: data com a capa do livro, clima e previsão, sol, lua, estação do ano e feriado, que mudam com a hora, agenda, manchetes e personagens, cada linha opcional), cada um ligado a um modo; o grifo pode mudar a cada bloqueio
- **Meta do ano** em livros, **gráfico das próximas 24 horas** e **tamanho da letra**
- Integração (só leitura) com o **Reading Insights** (janela, meta e contagem do ano) e o **Calibre** (posição na série, livros que acabaram de chegar)
- **Dos seus plugins**: no painel, os personagens do capítulo do **X-Ray** (original ou offline), os grifos para revisar hoje no modo Estudo do **Page Scrubber**, as tarefas da nota do dia do **Obsidian** e as notícias salvas, numa linha discreta e numa janela
- **Cofre do Obsidian pelo WebDAV** (Koofr, Nextcloud...): uma cópia no Kindle sincronizada nos dois sentidos, sem perder nada quando a mesma nota muda dos dois lados; e um navegador do cofre inteiro no servidor, pasta por pasta, para ler qualquer nota
- **Página Notas**: uma nota ou uma pasta do Obsidian no painel; anote, edite ou exclua no Kindle (um título por dia, a hora em cada anotação), leia a nota no próprio painel, numa área com páginas (▲ Acima, Abaixo ▼), antes de abrir, e veja o que mudou no Obsidian; marque as caixas de tarefa com um toque
- **Cofre do Obsidian no Kindle** (7.2): navegue pelo cofre sem Wi-Fi (pastas, notas fixadas e abertas há pouco), busque pelo nome ou pelo texto, abra a nota do dia (com o modelo do Obsidian), veja os títulos e siga as [[ligações]] de uma nota, e as notas que apontam para ela
- **Unidade visual**: a mesma barra de status em todos os modelos da tela de descanso, com o nome do modelo discreto e a bateria; janelas e ícones no mesmo estilo do SimpleUI (no SimpleUI 3.x, as ações rápidas usam os símbolos dele)
- **Português, inglês e espanhol**
- **CalDAV** com usuário e senha do Armazenamento em nuvem
- **Nota do livro**: grifos e anotações da nota que o plugin **Tomedown** grava (só leitura, sem internet)
- **Notícias (RSS)**: manchetes dos grupos de feeds do plugin **RSS Reader** (também no modelo Almanaque da tela de descanso), com o texto completo de cada notícia, baixado aos poucos e guardado para ler sem internet numa janela em tela cheia com tamanho de letra ajustável (A− / A+), texto justificado, notícia anterior/próxima e marca de lidas; no painel, a página Notícias como uma primeira página (destaque, dias e contagem das novas) e **Lidas ✓** para marcar todas
- **Salvar notícias** como notas em Markdown, com um comentário seu (para ler depois sem internet ou no Obsidian)
- **Janela da bateria**: dias que ainda dura, ritmo desde a recarga, consumo do painel e gráfico do nível por dia
- **Tela de descanso sem números**, se quiser (modos Calmo, Agenda, Almanaque ou Capa); e toque nos itens da tela de descanso logo depois de acordar
- **AI Assistant**: com o plugin instalado, "Resumo (IA)" nos detalhes do livro em leitura
- **Modo viagem** (sem clima nem downloads) e **modo foco de leitura**
- **Atualização pelo próprio plugin**, com as novidades antes de instalar e **volta à versão anterior** sem internet
- **Exportar e importar** as configurações
- **Economia de bateria** no painel: relógio de 5 em 5 minutos, menos refresh completo, nada de rede em segundo plano, nova versão e textos completos só na tomada e o Wi-Fi ligado só para baixar desligado depois (sempre ou automática com pouca bateria)
- Leve para o Kindle: dados guardados em cache, só o relógio é atualizado a cada minuto e nenhum erro fecha o KOReader

## Imagens

Painel, página Hoje, com as abas embaixo (Ajustes e Fechar no fim), nos temas claro e escuro:

![Painel, tema claro](docs/preview-kindle.png) ![Painel, tema escuro](docs/preview-kindle-escuro.png)

Página Notas (a nota do Obsidian numa área de leitura com páginas), a tela de Anotar e a janela Ajustes do painel (com o modo):

![Página Notas](docs/painel-notas.png) ![Anotar em tela cheia](docs/anotar.png) ![Ajustes do painel](docs/popup-ajustes.png)

O cofre do Obsidian no Kindle (7.2): o navegador, sem Wi-Fi, e a nota com Títulos e Ligações:

![Cofre no Kindle](docs/cofre.png) ![Nota com títulos e ligações](docs/cofre-nota.png)

Modelos da tela de descanso: Completa, Leitura, Capa e Almanaque:

![Tela de descanso, modelo Completa](docs/descanso-completa.png) ![Tela de descanso, modelo Leitura](docs/descanso-leitura.png) ![Tela de descanso, modelo Capa](docs/descanso-capa.png) ![Tela de descanso, modelo Almanaque](docs/descanso-almanaque.png)

Janelas do painel:

![Janela do clima](docs/popup-clima.png) ![Janela da agenda](docs/popup-agenda.png) ![Janela de tarefas](docs/popup-tarefas.png) ![Detalhes de uma tarefa](docs/popup-tarefa-detalhes.png) ![Projetos do Mindwtr](docs/popup-projetos.png) ![Leitura da semana](docs/popup-semana.png)

As imagens usam dados de exemplo (livros, nomes e agenda inventados).

## Instalação

1. Baixe o repositório (**Code › Download ZIP**), descompacte e renomeie a pasta para `repouso.koplugin`.
2. Copie essa pasta para `koreader/plugins/` no Kindle, pelo USB (a pasta `tests` pode ser apagada).
3. Reinicie o KOReader. O menu fica em **Ferramentas › Repouso (dashboard)**.
4. Abra **Repouso › Configuração guiada…** para escolher a cidade, os calendários e as tarefas.

Para atualizar depois: **Repouso › Atualização e ajuda › Atualizar plugin**. Calendários e configurações ficam fora da pasta do plugin e não são apagados.

O guia completo, com todas as opções, está em [docs/manual.md](docs/manual.md). As mudanças de cada versão estão em [NOVIDADES.md](NOVIDADES.md).

## Plugins e serviços de referência

O Repouso conversa com estes projetos e segue o jeito deles. Não traz código de nenhum: lê os arquivos que eles gravam ou chama as ações públicas deles, e nunca muda as configurações de outro plugin.

**Base**

- [KOReader](https://github.com/koreader/koreader): o leitor onde o Repouso roda (widgets, tela de descanso, Armazenamento em nuvem, rede).
- [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin): o parâmetro visual (janelas, ícones, ações rápidas) e a lista "Quero ler" das sugestões. O Repouso convive com ele sem interferir.

**Tarefas e notas**

- [Obsidian](https://obsidian.md): o cofre de notas (nota do dia, página Notas, notícias salvas).
- [TaskNotes](https://github.com/callumalpass/tasknotes) (plugin do Obsidian): o formato das tarefas (uma nota por tarefa) e a configuração dele (pasta, campos, status).
- [Mindwtr](https://github.com/dongdongbh/Mindwtr): as tarefas pelo WebDAV (foco, prazos, projetos).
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

**Dados**

- [Open-Meteo](https://open-meteo.com) (sem chave) e [Pirate Weather](https://pirateweather.net) (com a sua chave): o clima.
- Calendários em iCalendar (.ics), de qualquer serviço que publique um endereço.

## Créditos

Ícones: [Solar Icons](https://icon-sets.iconify.design/solar/), de 480 Design, sob a licença [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Os SVGs em `icons/` foram ajustados (cor preta e traço mais grosso para o e-ink).
