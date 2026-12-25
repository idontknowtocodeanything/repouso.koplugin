# Manual do Repouso

[README](../README.md) · [Novidades](../NOVIDADES.md) · [Créditos](creditos.md)

1. [Começar](#1-começar)
2. [Tela de descanso e painel](#2-tela-de-descanso-e-painel)
3. [Aparência](#3-aparência)
4. [Agenda](#4-agenda)
5. [Clima](#5-clima)
6. [Tarefas](#6-tarefas)
7. [Notas](#7-notas)
8. [Notas à mão](#8-notas-à-mão)
9. [Notícias](#9-notícias)
10. [Livros e leitura](#10-livros-e-leitura)
11. [Bookshelf, SimpleUI e gestos](#11-bookshelf-simpleui-e-gestos)
12. [Relógio de mesa](#12-relógio-de-mesa)
13. [Receitas](#13-receitas)
14. [Bateria e rede](#14-bateria-e-rede)
15. [Problemas](#15-problemas)
16. [Para desenvolver](#16-para-desenvolver)

O menu fica em **Ferramentas › Repouso (dashboard)**. Neste manual, os caminhos começam dentro dele.

## 1. Começar

**Instalar:** veja o [README](../README.md#instalação). Depois, em **Configuração guiada…**, faça só os passos que usa. Com algo já configurado, ela passa para **Atualização e ajuda**.

**Atualizar:** **Atualização e ajuda › Procurar atualização**. Também há um aviso por dia, se o Wi-Fi já estiver ligado. **Voltar à versão anterior** desfaz a troca, sem internet. Configurações, calendários e notas não são tocados.

**O menu**

| Item | O que tem |
|---|---|
| Abrir o painel | o painel |
| Modelo do painel · Modelo da tela de descanso | o que aparece em cada tela; a primeira linha do segundo é **Usar como tela de descanso** |
| Relógio de mesa · Notas à mão | deixar a hora na tela e escrever com o dedo |
| Ver agora | tela de descanso, dados dos seus plugins e nota do livro; e a agenda, o clima, a leitura da semana e a bateria, quando o painel não os abre com um toque |
| Atualizar tudo agora | calendários, tarefas, clima, notícias e cofre, de uma vez. Sem nada configurado, o lugar é da **Configuração guiada…** |
| Economia de bateria | economia, modo viagem, painel aberto, de quanto em quanto tempo a hora muda e a limpeza da tela |
| Avançado | Calendário, Tarefas, Clima, Livros e leitura, Notícias, Cofre do Obsidian, Tela e letra (com o tema e os toques), Idioma e, com o Bookshelf, os cartões |
| Atualização e ajuda | atualizar, configuração guiada, testar, cópia das configurações e diagnóstico |

Uma linha com um valor (`Meta diária: 30 min`) abre a janela do número ou troca de valor a cada toque. O toque longo explica a opção.

**Quem vem do antigo `dashboard.koplugin`:** apague a pasta antiga, instale esta e copie `calendarios.txt` e os `.ics` de `koreader/dashboard/` para `koreader/repouso/`.

## 2. Tela de descanso e painel

| | Tela de descanso | Painel |
|---|---|---|
| Aparece | sozinha, quando o Kindle bloqueia | quando você abre: **Abrir o painel**, um gesto ou um atalho |
| Relógio | parado na hora do bloqueio | anda |
| Toque | desbloqueia | abre o item tocado |

O relógio da tela de descanso não anda porque o Kindle está dormindo, e é isso que poupa a bateria. Para usar só o painel, desligue **Usar como tela de descanso**.

### Modelos

Cada tela tem o seu modelo.

**No painel:** **Dia** (em faixas ou com capas) ou **Livro**. Escolha em **Mais › Modelo**.

**Na tela de descanso**, em **Modelo da tela de descanso** (no menu, ou em **Mais › Ajustes do painel**, com qualquer aba aberta):

| Linha | O que faz |
|---|---|
| **Automática** | escolhe a tela mais útil a cada bloqueio. Já vem ligada numa instalação nova |
| **Livro aberto** | o que ela mostra com um livro aberto: com detalhes, só a capa ou o Dia |
| **Dia** | em faixas ou com capas, e as partes que aparecem |
| **Sempre o mesmo** | um modelo só, a qualquer hora: Dia, Livro, Só a capa, Grifo, Nota à mão ou Calendário |

A **Automática** mostra o primeiro que servir:

1. um compromisso com hora em andamento, ou que começa em até 3 horas: **Compromisso**, com o que vem depois;
2. um livro aberto: o que você escolheu em **Livro aberto**;
3. senão, o **Dia**. Das 20 h em diante, os itens de dia todo de hoje saem e, sem mais nada hoje, **Amanhã** vem primeiro.

Ela decide na hora do bloqueio. Com o Kindle bloqueado, a tela não muda sozinha: a próxima escolha é no próximo bloqueio. O **Diagnóstico da tela de descanso** diz qual foi a última escolha e por quê.

Quem já usava um modelo que saiu da lista (**Compromisso** na tela de descanso; **Compromisso**, **Calendário**, **Só a capa**, **Grifo** ou **Nota à mão** no painel) continua com ele, até escolher outro.

O que não cabe no Dia vira "+3".

<p>
<img src="descanso-completa.png" width="32%" alt="Dia com capas">
<img src="descanso-faixas.png" width="32%" alt="Dia em faixas">
<img src="descanso-leitura.png" width="32%" alt="Livro">
<img src="descanso-capa.png" width="32%" alt="Só a capa">
<img src="descanso-grifo.png" width="32%" alt="Grifo">
<img src="descanso-compromisso.png" width="32%" alt="Compromisso">
<img src="descanso-mes.png" width="32%" alt="Calendário do mês">
</p>

### Usar o painel

<p>
<img src="preview-kindle.png" width="32%" alt="Painel claro">
<img src="preview-kindle-escuro.png" width="32%" alt="Painel escuro">
</p>

- **Abas:** Hoje, Semana, Tarefas, Notas, Notícias, **Mais** e **Fechar**. Toque ou deslize para os lados. Para mudar a ordem: **Mais › Ajustes do painel › Ordem das abas**, em qualquer página, com ▲ e ▼. O painel continua abrindo em Hoje, e **Mais** e **Fechar** ficam no fim.
- **Mais:** atualizar, nota à mão, relógio de mesa, [receitas](#13-receitas), jogos, o modelo da página Hoje e os ajustes da página aberta. Um toque fora fecha a janela.
- **Toque:** um compromisso, o clima, uma tarefa ou um livro abrem os detalhes; em Hoje, o resto da agenda e a linha das tarefas levam às abas Semana e Tarefas; **mais N ›**, em Semana e Tarefas, abre a lista a partir do que não coube; o relógio e a data abrem o mês; um dia da faixa da semana ou do mês abre os eventos e as tarefas dele.
- **Toque longo:** num livro, os detalhes; no relógio, claro ou escuro; no resto, atualiza tudo.
- **Jogos:** em **Mais**, o Sudoku, a Tabela de Schulte e os jogos instalados como plugins do KOReader, cada um com seu desenho. Um toque abre o jogo; ao fechá-lo, você volta à lista. O último jogo que você abriu vem primeiro na lista e ganha um botão ao lado de **Jogos ›**, em **Mais**. O Sudoku é guardado enquanto você joga. **Escolher os jogos** mostra um catálogo de jogos de outros repositórios. Primeiro vêm os nove testados com o Repouso: toque em um para ver o desenho, a licença e a tela dele, e em **Instalar** para baixá-lo. Com o plugin [Storefront](https://github.com/ultimatejimmy/storefront.koplugin) instalado, vêm depois todos os jogos do catálogo dele, dos mais aos menos estrelados. O botão do alto diz a ordem e o tipo (**Estrelas · todos ›**) e abre os dois: a ordem pode ser **Mais estrelas**, **Atualizados há pouco**, com a data em cada linha, ou **Nome, de A a Z**, e o tipo, tabuleiro, números, palavras, cartas ou outros. A escolha fica guardada. Na mesma página, **Buscar ›** procura no nome e na descrição. O Repouso não testou esses: **Instalar pelo Storefront** passa o pedido ao Storefront, que baixa o jogo e avisa das atualizações. No fim, **Reiniciar agora** já deixa o jogo na lista. **Mostrar na lista** marca quais dos instalados aparecem.
- **Atualizar:** toque em "atualizado 21:10", no alto, em **Mais › Atualizar agora** ou em **Atualizar tudo agora**, no menu. "Atualizado há 7 h" quer dizer que faltou Wi-Fi.
- **Voltar:** o botão com ‹ leva à lista de onde você veio; × ou um toque fora da janela volta ao painel.

<p>
<img src="popup-mais.png" width="32%" alt="Janela Mais">
<img src="popup-ajustes.png" width="32%" alt="Ajustes da página Hoje">
</p>

## 3. Aparência

- **Tema** (**Avançado › Tela e letra**): claro, escuro, o modo noturno do KOReader, o pôr do sol ou um horário fixo.
- **Relógio do painel** (**Mais › Ajustes do painel**, na página Hoje): clássico, placas ou módulos, tamanho e negrito.
- **Tela de descanso:** **Ver agora › Tela de descanso** mostra a tela sem bloquear. Em **Avançado › Tela e letra**, **Ao acordar** a deixa alguns segundos, para tocar num item, e **Altura do rodapé** sobe o rodapé se ele ficar perto da borda.
- **Letra** (**Tela e letra**): com serifa ou a do KOReader, em três tamanhos.
- **Contagem regressiva** (**Avançado › Calendário**): até 8 datas. `30/12/2026 Viagem` vale uma vez; `25/12 Natal`, todo ano.
- **Semana começa** e **Números das semanas** (**Tela e letra**): no calendário do mês.
- **Grifo do dia** (**Avançado › Livros e leitura**): de quais livros vem e se troca a cada bloqueio.
- **Resumo da manhã**: desligado de início; ligue em **Mais › Ajustes do painel**, na página Hoje. Aparece uma vez por dia, na primeira vez que você abre o painel, entre 5 h e 11 h.
- **Idioma** (**Avançado**): português, inglês ou espanhol.

## 4. Agenda

<p>
<img src="painel-semana.png" width="32%" alt="Aba Semana">
<img src="popup-agenda.png" width="32%" alt="Janela da agenda">
</p>

### Adicionar calendários

| Fonte | Como |
|---|---|
| Arquivo | copie os `.ics` para `koreader/repouso/` ([exemplo](../exemplo/exemplo.ics)) |
| Endereço | **Avançado › Calendário › Calendários por URL › Adicionar URL…** |
| Vários endereços | `koreader/repouso/calendarios.txt`, um por linha ([exemplo](../exemplo/calendarios.txt)) |
| CalDAV com senha | cadastre o servidor em **Armazenamento em nuvem** do KOReader (WebDAV) e adicione `caldav https://…` |

**Google Agenda:** no computador, **Configurações › a agenda › Integrar agenda › Endereço secreto no formato iCal**. Cole no `calendarios.txt`. Trate esse endereço como uma senha: quem o tem vê a sua agenda.

Para dar nome a um calendário, escreva `Trabalho | https://…`.

### Escolher o que aparece

Em **Avançado › Calendário**:

- **Dias à frente**, **lembrete** e **atualização automática**.
- **Calendários na tela**, depois de baixar algum: sempre, nunca ou só nos dias de semana.
- **Esconder eventos por palavra** e **Esconder convites recusados**.
- **Feriados estaduais:** os do seu estado. Os da sua cidade vão em `koreader/repouso/feriados.txt` ([exemplo](../exemplo/feriados.txt)).

Em **Mais › Ajustes do painel**, na página Semana: **feriados nacionais**, **calendário de cada evento** (o nome dele, quando há mais de um), **local do evento** e **tarefas com prazo**.

Repetições, fusos horários e eventos alterados do `.ics` são entendidos. Repetições por hora ou por número da semana (`BYHOUR`, `BYWEEKNO`) mostram só a primeira data.

## 5. Clima

<p>
<img src="popup-clima.png" width="32%" alt="Janela do clima">
</p>

- **Cidade:** em **Avançado › Clima › Cidade**.
- **Fonte:** [Open-Meteo](https://open-meteo.com), sem chave, ou [Pirate Weather](https://pirateweather.net), com chave gratuita em **Chave do Pirate Weather…**. Se o Pirate Weather falhar, vale o Open-Meteo.
- **Previsão completa:** toque no clima do painel.
- **Aviso de calor e frio:** nos limites que você escolher. O índice UV aparece quando é 8 ou mais.

## 6. Tarefas

<p>
<img src="painel-tarefas.png" width="32%" alt="Aba Tarefas">
<img src="popup-tarefa-detalhes.png" width="32%" alt="Uma tarefa">
<img src="popup-projetos.png" width="32%" alt="Projetos">
</p>

A aba usa o **Mindwtr** ou o **TaskNotes**. Escolha em **Mais › Ajustes do painel**, com a aba aberta.

### Mindwtr

1. No Mindwtr, ligue a sincronização por WebDAV, sem criptografia.
2. No KOReader, cadastre o mesmo servidor em **Armazenamento em nuvem**.
3. No Repouso, toque em **Avançado › Tarefas (Mindwtr)**, escolha o servidor e a pasta do Mindwtr.

Dá para criar uma tarefa, marcar **Feita ✓**, adiar para **Amanhã**, marcar os itens da lista e **Editar** o nome, o prazo, o início e a descrição. **Feita** e **Amanhã** valem no toque: a tarefa sai da lista e **Desfazer** fica 20 segundos na tela. Só depois a mudança vai para o Mindwtr. Sem Wi-Fi, espera numa fila e vai quando ele conectar. Se o nome, o prazo ou o início também mudou noutro aparelho antes do envio, ou se a tarefa já foi concluída ou apagada lá, vale o que está no Mindwtr, e o que você escreveu no Kindle fica na nota local **Edições do Mindwtr**.

- **Por vir** mostra as tarefas que começam nos próximos 7 dias.
- **Tarefas com prazo na agenda** junta as duas coisas, sem repetir as que já vêm do Google Agenda.

### TaskNotes

Lê as tarefas da cópia do cofre no Kindle ([Notas](#7-notas)), com a pasta, os campos e os status da configuração do próprio TaskNotes. Dá para criar, marcar como feita e desfazer. As recorrentes são marcadas no Obsidian.

A fonte escolhida vale em todo o Repouso: página Hoje, agenda, resumo da manhã, tela de descanso, relógio de mesa e cartões.

## 7. Notas

A aba tem duas seções: **Locais**, só no Kindle e sem configurar nada, e **Obsidian**, a cópia do seu cofre.

<p>
<img src="painel-notas.png" width="32%" alt="Aba Notas">
<img src="cofre.png" width="32%" alt="Cofre">
<img src="cofre-nota.png" width="32%" alt="Uma nota aberta">
</p>

### Ligar o cofre do Obsidian

1. No KOReader, cadastre o servidor WebDAV (Koofr, Nextcloud…) em **Armazenamento em nuvem**. No Koofr, o endereço é `https://app.koofr.net/dav/Koofr`, com uma senha de app.
2. No Repouso, **Avançado › Cofre do Obsidian › Servidor WebDAV** e escolha a pasta do cofre ou uma nota só.

Sem servidor, escolha apenas a **Pasta no Kindle** e copie o cofre por cabo ou Syncthing. Para usar só as notas locais, desligue **Integração com o Obsidian**.

### Como sincroniza

- Vale nos dois sentidos, em segundo plano e só com o Wi-Fi ligado. **Sincronizar ›**, na aba Notas, faz na hora. Com o [Storefront](https://github.com/ultimatejimmy/storefront.koplugin) instalado, o Repouso baixa em segundo plano um de cada vez com os outros plugins; com pouca memória, o que é automático fica para a próxima atualização, e o que você pede começa em até 20 segundos.
- Se a nota mudou nos dois lados, ficam as duas: a do Kindle vira `nota (Kindle).md`.
- Uma nota vazia no Kindle não sobe: a do servidor volta. Para tirar a nota dos dois lados, use **Excluir**.
- Entram as notas `.md` até 2 MB e os arquivos `.base`. Imagens e pastas ocultas ficam de fora; dos desenhos do caderno, só o envio.

### Ler e escrever

- **Todas ›**, em **Locais**, lista todas as notas e os desenhos quando eles não cabem na aba, com busca (no nome e, se não achar, no texto) e a ordem.
- **Área de leitura:** o toque vira a página; o toque longo edita. Tocar numa caixa ○ marca a tarefa. O alfinete, embaixo, põe a nota no alto da lista; cheio, a nota está fixada, e outro toque tira.
- **+ Nota** (a primeira linha é o título; a nota só é criada ao tocar em **Salvar**), **Anotar** (acrescenta no fim do texto, acima do desenho, sem data nem hora), **Editar** e **Excluir**. **Mais… › Renomear** muda o nome da nota: as páginas à mão, o alfinete e as ligações [[ ]] das outras notas vão junto, e no servidor a nota nova sobe antes de a antiga sair (se a antiga mudou no Obsidian, ficam as duas). A nota do dia e a nota única da sincronização não mudam de nome. A data de cada nota fica na lista, em dd/mm/aaaa. O rascunho é guardado enquanto você digita.
- **Escrever e desenhar na mesma nota:** a nota é uma página só. **Abrir › À mão** abre essa página com o texto em cima e o espaço da caneta embaixo; ao fechar, a nota mostra os dois, na mesma página se couberem. Um toque no texto (ou **Arquivo › Escrever com o teclado**) volta ao teclado. Se o texto cresce, o desenho desce junto, sem mudar. De um texto comprido aparece só o fim; numa página já escrita até embaixo, o texto não aparece. Não dá para escrever por cima do texto. Outra página, só pelo **+** do caderno. Numa página solta, **Escrever com o teclado** a transforma em nota. As páginas de uma nota saem da lista e a acompanham se ela mudar de nome, também no Obsidian; se você excluir a nota, elas voltam como "À mão". Com o servidor do Obsidian, a imagem sobe para a pasta `Repouso` do cofre, só do Kindle para lá.
- **Nota do dia:** a nota de hoje, criada se faltar. No Obsidian, com a pasta, o nome e o modelo das Notas diárias. Em **Locais** ou sem o Obsidian, fica só no Kindle.
- **Cofre ›:** pastas, busca (no nome e, se não achar, no texto), etiquetas, fixadas, as abertas há pouco e, no fim, os desenhos.
- **Numa nota:** títulos e ligações. O toque longo seleciona texto.
- **Ligações:** as notas a que esta leva e as que levam a ela. **+ Ligação** escolhe outra nota numa lista e põe `[[Nome]]` no fim do texto; **Desfazer** tira a última. Funciona também em **Locais**, sem o Obsidian.
- **Grafo:** o desenho das notas ligadas, só no cofre do Obsidian.
- **Dataview:** blocos `LIST` e `TABLE` com `FROM`, `WHERE`, `SORT` e `LIMIT`. `TASK`, `GROUP BY` e `dataviewjs` não funcionam.
- **Bases:** arquivos `.base` como tabela ou cartões, só para ler.
- **Cofre no servidor (Wi-Fi):** lê ou exclui notas direto no servidor.

## 8. Notas à mão

Um caderno para escrever com o dedo. Abra em **À mão**, na aba Notas, ou na caneta do relógio de mesa. Cada desenho é uma nota: **À mão** começa um novo, e os outros estão na lista da aba. Com o Ink Away ligado, também: **À mão** abre o caderno do Repouso. Com uma nota só para tudo (sincronização numa nota), **À mão** abre a página dela.

<p>
<img src="caderno.png" width="32%" alt="Caderno">
<img src="caderno-caneta.png" width="32%" alt="Caneta">
<img src="caderno-zoom.png" width="32%" alt="Zoom">
</p>

- **Barra:** toque numa ferramenta para usar e de novo para os ajustes dela.
- **Caneta:** caneta, lápis ou marcador, em três tamanhos. **Alisar a linha tremida** firma o traço. **Segurar para endireitar** deixa reta uma linha comprida quando você para o dedo no fim.
- **Borracha:** o traço inteiro ou só a área. **Limpar a página** apaga tudo e pode ser desfeito; **Arquivo › Apagar esta página** é definitivo.
- **Páginas:** nas de uma nota, ‹ e › viram a página; **+** cria uma nova. Num desenho solto não há esse botão: os outros estão na aba **Notas** (todos, em **Todas ›** ou no fim de **Cofre ›**). Sem as abas, ou com uma nota só para tudo, o botão é **Desenhos** e os abre.
- **Desfazer:** pelo botão ou com um toque de dois dedos.
- **Zoom:** pela lupa ou abrindo dois dedos, até 400%. A mãozinha move a página.
- **Ajustes:** o papel e **Recolher a barra**. O lado da barra, o espaço das linhas e o traço fluido aparecem para quem já os mudou.
- **Camadas:** até cinco, em **Arquivo › Camadas**, para quem já as usa em algum desenho.
- **Mão apoiada:** a palma parada é ignorada.

As páginas são gravadas sozinhas em `koreader/repouso/maos`. A mais nova pode aparecer na tela de descanso.

### Com o Ink Away

Com o [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin) instalado, o caderno abre dentro dele, em **Notas do Repouso**, na pasta "Repouso" da biblioteca. As notas são as mesmas nos dois:

- Fechar a nota num lado atualiza o outro. **Sincronizar com o Ink Away agora** faz na hora.
- Se a mesma página mudou nos dois, ficam as duas versões. Apagar num lado não apaga no outro.
- Textos, imagens e preenchimentos ficam só no Ink Away. As camadas chegam lá juntas, sem as ocultas.
- O caderno que o Repouso abria antes da 7.13 é copiado uma vez, e o original fica como estava.

Para usar sempre o caderno do Repouso, desligue **Usar o Ink Away, se instalado**.

## 9. Notícias

<p>
<img src="painel-noticias.png" width="32%" alt="Aba Notícias">
</p>

As manchetes vêm da lista do plugin **RSS Reader** ou, sem ele, de `koreader/repouso/feeds.txt` ([exemplo](../exemplo/feeds.txt)). Escolha os feeds no botão **Grupos**: só os marcados são baixados.

- **Ler:** o toque abre o texto completo, que fica guardado para ler sem internet. **Mais… › Ver as figuras** baixa as imagens uma a uma.
- **Selecionar texto:** toque longo e arraste, como no KOReader. O menu ao lado do trecho copia, traduz ou consulta o dicionário.
- **Jornal do dia:** junta as notícias num arquivo e abre no leitor. Não entra no histórico nem nas estatísticas.
- **Salvar:** grava a notícia em Markdown, em `Para ler depois`, no cofre sincronizado; sem ele, em `koreader/repouso/salvas`. Outra pasta: **Avançado › Notícias**.
- **Limpeza automática:** em **Mais › Ajustes do painel**, com a aba aberta: quantas por feed (20) e o prazo para apagar, de 3 a 30 dias ou nunca. De início, as que saíram do feed ficam 3 dias, e as que ainda estão nele, até 14. As 3 mais novas de cada feed e as salvas ficam sempre.

## 10. Livros e leitura

<p>
<img src="popup-leitura.png" width="32%" alt="Leitura da semana">
</p>

- **Lendo agora:** capa, progresso e tempo para terminar. O toque longo abre os detalhes, com **Hoje não** e **Nunca** para as sugestões e, no livro em leitura, **X-Ray**, **Estudar** (Page Scrubber) e **Anotações** (Ink Away), se estiverem instalados.
- **Próximas leituras:** a lista "Quero ler" do SimpleUI ou uma coleção do KOReader e, depois, sugestões: a próxima da série, o mesmo autor, os livros novos. Ajuste em **Avançado › Livros e leitura**.
- **Metas:** por dia e por ano, em **Avançado › Livros e leitura**.
- **Leitura da semana:** toque nas estatísticas. Precisa do plugin Estatísticas do KOReader; **Calendário** abre o calendário de leitura dele e, ao fechar, você volta ao painel.

Com estes plugins instalados, o Repouso também mostra: personagens do capítulo (X-Ray), nota do livro (Tomedown), grifos para revisar (Page Scrubber) e resumo (AI Assistant). Ele só lê os dados deles.

## 11. Bookshelf, SimpleUI e gestos

O Repouso convive com os dois e não altera os arquivos nem as telas deles.

### Cartões no Bookshelf

| Cartão | Mostra |
|---|---|
| Repouso | o dia, o clima, a agenda e as tarefas |
| Agenda | os próximos dias: compromissos, feriados e tarefas com prazo, como na página Semana |
| Tarefas · Clima · Notícias | cada assunto sozinho |
| Contagem regressiva | quantos dias faltam para as datas cadastradas |
| Nota à mão | a página mais nova; o toque abre essa nota ou, nos ajustes do cartão, um desenho novo |
| Nota fixada | o texto da nota fixada na aba Notas (botão do alfinete), inteira ou só o que falta fazer |
| Atalhos | painel, nota, tarefa nova e relógio de mesa; nos ajustes, também agenda, notícias, clima e jogos |

- **Pôr:** na lista de módulos do Bookshelf, grupo Repouso, ou em **Avançado › Cartões do Repouso no Bookshelf**.
- **Ajustar:** no Bookshelf, toque e segure o cartão **› Ajustes do módulo**. Em Tarefas, **Ao tocar** pode ser **marcar como feita**, com **Desfazer**. Na Agenda, **Detalhes** mostra a hora em que acaba, o lugar e o calendário; em Notícias, de onde vem e há quanto tempo.
- **Tamanho:** o cartão ocupa a célula inteira, em qualquer zoom.
- **Espaço vazio ou páginas a mais ao mudar o zoom:** ligue **Preencher a largura no Bookshelf**, na mesma lista de cartões. Os cartões do painel de cima, também os que não são do Repouso, ocupam a largura toda na mesma proporção, e mudar o zoom não cria páginas enquanto eles cabem. As páginas que você cria no editor do Bookshelf continuam separadas. A arrumação guardada só muda se você mudar algo no editor do Bookshelf.
- No modo lista do Bookshelf, os cartões aparecem só no painel de cima.

### SimpleUI e gestos

- **SimpleUI › Ações rápidas:** Repouso, Agenda, Clima, Notícias, Tarefas, Nova tarefa, Leitura, Livro atual, Notas, Nota à mão e Relógio de mesa. Elas só aparecem na lista: você escolhe quais usar.
- **Gestos do KOReader:** as ações começam por "Repouso:". São elas: painel, agenda, clima, notícias, tarefas, nova tarefa, leitura da semana, livro em leitura, notas, nota à mão, relógio de mesa, jogos, receitas e atualizar tudo.

## 12. Relógio de mesa

<p>
<img src="relogio-mesa.png" width="100%" alt="Relógio de mesa, Pomodoro, uma tarefa e o clima em paisagem">
</p>

Fica em **Mais › Relógio de mesa**. O Kindle não dorme com ele aberto: prefira a tomada. Abaixo de 15% de bateria, volta a bloquear. Depois de meia hora fora da tomada, **Testar configuração** mostra o gasto por hora.

Toque na data, no clima, numa tarefa ou num compromisso para abrir. Em paisagem, a hora volta depois de 5 minutos sem toque. Os avisos do Repouso saem na posição do relógio; os do próprio KOReader, em pé. Para editar uma tarefa, use o relógio em pé.

O botão ≡, no canto de cima, abre o menu:

| Linha | Opções |
|---|---|
| Estilo | Clássico ou Placas |
| Posição | Uma linha, Empilhada (horas em cima, minutos embaixo) ou Girar |
| O que aparece | Só a hora, o próximo Compromisso ou a faixa do Dia |
| Tema | Claro, Escuro ou **Noite ›**, com o horário e o nível da luz |

Ao lado dele, dois botões só com o ícone: a **caneta** abre a Nota à mão, uma página para escrever, com a hora em cima; o **tomate** abre o Pomodoro. Em pé, a bateria fica embaixo, junto da cidade.

- **Noite:** a luz fica apagada de dia e acende à noite no nível escolhido. Se você mudar a luz à mão, ela fica assim até a troca seguinte. Ao sair do relógio, volta ao que era. Nesse horário a hora anda de 5 em 5 minutos; um toque na tela mostra a hora certa. Com o Pomodoro ou um menu aberto, ela anda a cada minuto.
- **Pomodoro:** 25 minutos de foco, 5 de pausa e, depois de quatro focos, 15. Toque no tomate e escolha uma tarefa de hoje, com as que estão em foco (★) primeiro, ou **Só o tempo**: a contagem já começa. A tarefa continua nos focos seguintes até ficar pronta ou você trocar. O fim de cada etapa pisca a tela. A pausa começa sozinha e mostra a tarefa, com **Feita ✓**; o foco seguinte espera **Começar**. Na pausa aparece quantos focos você completou hoje, no total e naquela tarefa; a conta recomeça à meia-noite, e um foco interrompido não entra. **Parar o tempo**, ao lado da hora, segura a contagem do foco ou da pausa, e **Continuar** segue de onde ela estava; um foco que você parou e continuou também conta quando chega ao fim. Para encerrar, toque no tomate de novo. Sair do relógio encerra a contagem, a não ser com o tempo parado: na volta ela está lá, até por 3 horas ou até o KOReader reiniciar.
- **Nota à mão:** abre a página de hoje do caderno. O botão de baixo mostra as [ferramentas](#8-notas-à-mão). **Fechar** grava e volta.

## 13. Receitas

Ficam em **Mais › Receitas ›**. O celular manda a receita, e o Kindle a guarda para usar sem internet. Cabem até 30.

### Receber do celular

1. No Kindle, toque em **Receber ›**. Aparece um código na tela.
2. Aponte a câmera do celular para ele. Os dois precisam estar no mesmo Wi-Fi.
3. Na página que abre, cole o link da receita, ou o texto dela, e toque em **Enviar**. A página diz se deu certo.
4. No Kindle, toque em **Abrir a receita**, ou feche no × para só guardar.

Se a página não abrir, veja se o celular está no Wi-Fi, e não nos dados móveis, em VPN ou na rede de visitantes. A janela fecha sozinha depois de 10 minutos sem uso, ao bloquear ou se o Wi-Fi cair.

Funciona melhor com TudoGostoso e Panelinha. Se um site não deixar baixar, cole o texto (nome, ingredientes e preparo). O endereço é secreto, muda a cada vez e só funciona com a janela aberta.

As receitas ficam em `koreader/repouso/receitas` e não entram em Notas, na busca nem no cofre. Com 30 guardadas, o Repouso avisa e não apaga nenhuma: exclua uma para receber outra.

### De fora de casa, pelo Koofr (opcional)

Para mandar receitas sem o Kindle por perto, use uma pasta do Koofr.

1. Toque em **Sincronizar ›** uma vez. O botão aparece quando há um Koofr no Armazenamento em nuvem. O Repouso cria a pasta **Receitas** no Koofr do Armazenamento em nuvem do KOReader, fora do cofre do Obsidian. Se a pasta já tiver arquivos, ele pergunta antes de mexer neles.
2. Ponha nela um arquivo `.txt` ou `.md` com o link ou com a receita escrita. No Android, o HTTP Shortcuts faz isso pelo **Compartilhar**: um atalho **PUT** para `https://app.koofr.net/dav/Koofr/Receitas/{hora}.txt`, com o texto compartilhado no corpo e uma **senha de aplicativo** do Koofr, que abre a conta toda. Nunca use a senha principal.
3. O Kindle baixa a receita na próxima atualização no Wi-Fi, guarda e só então apaga o arquivo do Koofr.

### Cozinhar

<p>
<img src="receita-cozinhar.png" width="32%" alt="Um passo da receita, com o tempo contando">
</p>

- **A lista** começa pelas mais recentes; o botão de baixo muda para a ordem por nome. A receita em andamento fica no alto, em **Continuar**, por 12 horas, e abre no passo em que você parou.
- **A receita:** toque num ingrediente para marcar com ☑. **Texto todo ›** mostra tudo corrido e tem **Excluir**, que dá para desfazer.
- **Cozinhar ›** mostra um passo por vez, em letra grande. **Próximo ›** ou a metade direita da folha avança; **‹** ou a metade esquerda volta. **Ingredientes** abre a lista e volta ao mesmo passo. **Girar** deita a tela para um lado, para o outro e volta a ficar em pé.
- **A tela fica acesa** enquanto a receita está aberta e pode dormir depois de meia hora sem toque. Abaixo de 15% de bateria, fora da tomada, bloqueia como sempre.
- **Contar 30 min** aparece quando o passo diz um tempo, de até 3 horas. De "5 a 10 minutos", conta 5. O que falta fica no alto em todos os passos, e um toque ali leva ao passo do tempo, onde estão **Parar o tempo** e **Continuar**. Conta um por vez. No fim, a tela pisca e mostra o aviso até você tocar: o Kindle não tem som. Sair da receita encerra a contagem.
- **Ao bloquear com a receita aberta,** a tela de descanso mostra a receita inteira. Se não couber, em **Cozinhar** ficam o passo atual e os seguintes, com **Continua no Repouso** embaixo. Ao acordar, você volta ao mesmo passo. Com um tempo correndo, ela diz a hora em que acaba, mas o Kindle bloqueado não avisa: o aviso aparece quando você o acordar.

## 14. Bateria e rede

- Bloqueado, o Repouso não usa rede nem disco: mostra o que preparou com o Kindle acordado.
- Os downloads automáticos esperam o Wi-Fi já ligado. O Repouso só liga o Wi-Fi quando você pede.
- Com a rede ruim, a espera entre as tentativas cresce até 2 horas.

| Opção | O que faz |
|---|---|
| **Economia de bateria** | relógio a cada 5 minutos e nada baixado sozinho; liga sozinha abaixo de 20% |
| **Modo viagem** | sem clima e sem downloads automáticos |
| **Painel aberto** | se o Kindle bloqueia com o painel na frente; de início, só não bloqueia na tomada |
| **Hora do painel** | de quanto em quanto tempo a hora muda |
| Limpar a tela | segue a taxa de atualização em **Tela de tinta**, no KOReader: trocar de aba, um passo da receita ou 15 minutos de painel parado contam como uma página |
| **Ver agora › Bateria** | quantos dias ela ainda dura e quanto o painel gastou |

## 15. Problemas

| O que acontece | O que fazer |
|---|---|
| Algo não atualiza | **Atualização e ajuda › Testar configuração** diz o que falhou e como resolver |
| A tela de descanso não aparece | **Testes e diagnóstico › Diagnóstico da tela de descanso**, logo depois de acordar |
| O bloqueio demora | **Testes e diagnóstico › Medir a velocidade do bloqueio** |
| A tela ficou sem capas e ícones | o **Modo seguro** ligou depois de uma falha; desligue em **Testes e diagnóstico**, onde ele aparece enquanto está ligado |
| O KOReader fecha sozinho | desligue **Usar como tela de descanso**, em **Modelo da tela de descanso**; se continuar fechando, a causa é outra |
| A hora ou o dia estão errados | ajuste a hora e o fuso do Kindle |
| Livros sem capa | abra a pasta uma vez no modo mosaico do KOReader |
| O Mindwtr não lê | desligue a criptografia da sincronização dele |
| Personagens não aparecem | analise o livro antes, no X-Ray |
| Faltam cartões do Repouso no Bookshelf | **Testar configuração** percebe os arquivos que faltam e oferece **Reinstalar** |
| O KOReader não abre depois de atualizar | pelo cabo, apague `koreader/plugins/repouso.koplugin` e copie a pasta da versão nova |

**Certificados HTTPS:** se o certificado de um servidor já conferiu e deixa de conferir, o Repouso para antes de mandar a senha; **Testar configuração** explica e pergunta se você quer usá-lo mesmo assim. Um que nunca conferiu só gera aviso. "Vencido" ou "ainda não vale": confira a data do Kindle.

**Pedir ajuda:** **Testes e diagnóstico › Salvar relatório para enviar** grava `koreader/repouso/repouso-relatorio.txt`, sem senhas nem endereços secretos.

**Trocar de Kindle:** **Exportar configurações e notas** e **Importar configurações** usam `repouso-config.lua`. Não compartilhe esse arquivo, que pode ter os endereços dos calendários e a chave do clima. Exportar também guarda as notas locais e as páginas à mão em `repouso-notas-AAAA-MM-DD.zip`, na mesma pasta (ficam os dois mais novos; as notas do cofre não entram). Para tê-las de volta, copie as pastas `notas` e `maos` do zip para `koreader/repouso`.

**Limites:** o CalDAV foi testado só com respostas simuladas. O tempo para terminar um livro é uma estimativa.

## 16. Para desenvolver

### Arquivos

As configurações ficam em `koreader/settings/repouso.lua`; calendários, notas locais e caches, em `koreader/repouso/`.

### Testes

Rodam fora do Kindle, com LuaJIT e luafilesystem. O GitHub Actions roda todos a cada mudança.

```sh
luajit tests/run_all.lua             # todos
luajit tests/run_all.lua test_ics    # um arquivo
KOREADER_SRC=~/koreader luajit tests/run_all.lua test_koreader_api   # confere com o código do KOReader
```

### API

```lua
local R = require("pluginshare").repouso
R.show()             -- abre o painel
R.build("standby")   -- a tela de descanso, como widget
R.getEvents()        -- eventos
R.getWeather()       -- previsão guardada
R.getSuggestions()   -- livros sugeridos
```
