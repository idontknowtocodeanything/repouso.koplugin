# Manual do Repouso

[English](manual.md) · **Português**

[README](../README.pt.md) · [Créditos](credits.pt.md)

1. [Começar](#1-começar)
2. [Tela de descanso e painel](#2-tela-de-descanso-e-painel)
3. [Aparência](#3-aparência)
4. [Agenda](#4-agenda)
5. [Clima](#5-clima)
6. [Tarefas](#6-tarefas)
7. [Notas](#7-notas)
8. [Nota à mão](#8-nota-à-mão)
9. [Notícias](#9-notícias)
10. [Livros e leitura](#10-livros-e-leitura)
11. [Bookshelf, SimpleUI e gestos](#11-bookshelf-simpleui-e-gestos)
12. [Relógio de mesa](#12-relógio-de-mesa)
13. [Receitas](#13-receitas)
14. [Jogos](#14-jogos)
15. [Bateria e rede](#15-bateria-e-rede)
16. [Problemas](#16-problemas)
17. [Para desenvolver](#17-para-desenvolver)

O menu fica em **Ferramentas › Repouso (dashboard)**. Os caminhos deste manual começam dentro dele. As imagens têm dados inventados.

## 1. Começar

**Instalar:** veja o [README](../README.pt.md#instalação). Depois, em **Configuração guiada…**, faça só os passos que usa e termine em **Abrir o painel**.

**Atualizar:** **Atualização e ajuda › Procurar atualização**. Com o Wi-Fi já ligado, há também um aviso por dia. **Voltar à versão anterior** desfaz a troca, sem internet. Configurações, calendários e notas não são tocados.

| Item do menu | O que tem |
|---|---|
| Abrir o painel | o painel |
| Modelo do painel · Modelo da tela de descanso | o que aparece em cada tela |
| Relógio de mesa · Nota à mão | deixar a hora na tela; escrever com o dedo |
| Ver agora | a tela de descanso sem bloquear, a bateria, a nota do livro e os dados dos seus plugins |
| Atualizar agora | calendários, tarefas, clima, notícias e cofre, de uma vez |
| Economia de bateria | economia, modo viagem, painel aberto e de quanto em quanto tempo a hora muda |
| Avançado | calendário, tarefas, clima, notícias, cofre, livros, tela e idioma |
| Atualização e ajuda | versão, testes, diagnóstico, exportar e importar |

Quem vem do antigo `dashboard.koplugin`: apague a pasta antiga, instale esta e copie `calendarios.txt` e os `.ics` de `koreader/dashboard/` para `koreader/repouso/`.

## 2. Tela de descanso e painel

| | Tela de descanso | Painel |
|---|---|---|
| Aparece | sozinha, quando o Kindle bloqueia | quando você abre: menu, gesto ou atalho |
| Relógio | parado na hora do bloqueio, porque o Kindle dorme | anda |
| Toque | desbloqueia | abre o item tocado |

Para usar só o painel, desligue **Usar como tela de descanso**, em **Modelo da tela de descanso**.

### Modelos

<p>
<img src="pt/sleep-covers.png" width="24%" alt="Dia com capas">
<img src="pt/sleep-bands.png" width="24%" alt="Dia em faixas">
<img src="pt/sleep-book.png" width="24%" alt="Livro">
<img src="pt/sleep-event.png" width="24%" alt="Compromisso">
</p>

**No painel:** **Dia** (em faixas ou com capas) ou **Livro**, em **Mais › Modelos › Painel**.

**Na tela de descanso**, em **Modelo da tela de descanso** (no menu ou em **Mais › Modelos**):

| Linha | O que faz |
|---|---|
| **Automática** | escolhe a tela mais útil a cada bloqueio; já vem ligada |
| **Livro aberto** | o que ela mostra com um livro aberto: com detalhes, só a capa ou o Dia |
| **Dia** | em faixas ou com capas, e as partes que aparecem |
| **Sempre o mesmo** | um modelo fixo: Dia, Livro, Só a capa, Grifo, Nota à mão ou Calendário |

A **Automática** mostra o primeiro que servir:

1. um compromisso em andamento ou que começa em até 3 horas;
2. o livro aberto;
3. o **Dia**. Das 20 h em diante, sem mais nada hoje, **Amanhã** vem primeiro.

A escolha é feita no bloqueio e só muda no próximo. **Testes e diagnóstico › Ver diagnóstico** diz qual foi e por quê. Quem usava um modelo que saiu da lista continua com ele, até escolher outro.

### Usar o painel

<p>
<img src="pt/panel.png" width="32%" alt="Painel claro">
<img src="pt/panel-dark.png" width="32%" alt="Painel escuro">
<img src="pt/more.png" width="32%" alt="Janela Mais">
</p>

- **Abas:** toque ou deslize para os lados. **Mais › Ajustes do painel › Abas** muda a ordem e põe **Receitas**, **Jogos** e **Relógio de mesa** como abas; o painel abre sempre em Hoje.
- **Toque:** um compromisso, o clima, uma tarefa ou um livro abrem os detalhes. O relógio e a data abrem o mês. **mais N ›** mostra o que não coube, e **Semana ›** ou **+ N hoje ›** abre a Semana. Nela, um dia só com uma viagem em andamento mostra o nome dela e abre o evento.
- **Toque longo:** num livro, os detalhes; no relógio, claro ou escuro; no resto, atualiza tudo.
- **Mais:** relógio de mesa, receitas, jogos, os modelos e os ajustes da aba aberta. O que virou aba sai desta janela.
- **Atualizar:** toque em "atualizado 21:10", no alto, ou em **Atualizar agora**, em **Mais** e no menu. "Atualizado há 7 h" quer dizer que faltou Wi-Fi.
- **Voltar:** ‹ leva à lista de onde você veio; × ou um toque fora fecha a janela.

## 3. Aparência

- **Tema** (**Avançado › Tela e letra**): claro, escuro, o modo noturno do KOReader, o pôr do sol ou um horário fixo.
- **Letra** (**Avançado › Tela e letra**): com serifa ou a do KOReader, em três tamanhos.
- **Ao acordar** (**Avançado › Tela e letra**): deixa a tela de descanso alguns segundos, para tocar num item.
- **Contagem regressiva** (**Avançado › Calendário**): até 8 datas. `30/12/2026 Viagem` vale uma vez; `25/12 Natal`, todo ano.
- **Grifo do dia** (**Avançado › Livros e leitura**): de quais livros vem.
- **Idioma** (**Avançado › Idioma / Language**): português, inglês ou espanhol.

## 4. Agenda

<p><img src="pt/week.png" width="32%" alt="Aba Semana"></p>

### Adicionar calendários

| Fonte | Como |
|---|---|
| Arquivo | copie os `.ics` para `koreader/repouso/` ([exemplo](../exemplo/exemplo.ics)) |
| Endereço | **Avançado › Calendário › Calendários por endereço › Adicionar endereço…** |
| Vários endereços | `koreader/repouso/calendarios.txt`, um por linha ([exemplo](../exemplo/calendarios.txt)) |
| CalDAV com senha | cadastre o servidor em **Armazenamento em nuvem** do KOReader (WebDAV) e adicione `caldav https://…` |

**Google Agenda:** no computador, **Configurações › a agenda › Integrar agenda › Endereço secreto no formato iCal**. Trate esse endereço como uma senha: quem o tem vê a sua agenda.

**Pelo celular:** na janela do endereço, toque em **Pelo celular ›**, aponte a câmera para o código, cole o endereço na página e envie. Depois, toque em **Adicionar** no Kindle. A conexão não é cifrada: use um Wi-Fi de confiança. A lista mostra só o nome e o servidor.

Para dar nome a um calendário, escreva `Trabalho | https://…`.

### Escolher o que aparece

- **Nota**, na janela de um compromisso, abre a nota dele ou cria uma com a data e o título (`2026-12-11 Reunião de planejamento.md`), na seção aberta de Notas. Num evento repetido, cada data tem a sua; se o título ou a data mudar, o botão cria outra nota.
- Se a regra de um evento repetido não for toda entendida, a janela Agenda diz qual pode estar incompleto.
- **Avançado › Calendário:** dias à frente (hoje mais esse número de dias inteiros), lembrete, atualização automática, quais calendários aparecem e quando, **Esconder eventos por palavra** e feriados estaduais.
- **Feriados da sua cidade:** em `koreader/repouso/feriados.txt` ([exemplo](../exemplo/feriados.txt)).
- **Mais › Ajustes do painel**, na página Semana: feriados nacionais, calendário e local de cada evento, tarefas com prazo.

Repetições, fusos horários e eventos alterados são entendidos. Repetições por hora ou por número da semana (`BYHOUR`, `BYWEEKNO`) mostram só a primeira data.

## 5. Clima

<p><img src="pt/weather.png" width="32%" alt="Janela do clima"></p>

- **Cidade:** em **Avançado › Clima › Cidade**.
- **Fonte:** [Open-Meteo](https://open-meteo.com), sem chave, ou [Pirate Weather](https://pirateweather.net), com chave gratuita. Se o Pirate Weather falhar, vale o Open-Meteo.
- **Previsão completa:** toque no clima do painel.
- **Aviso de calor e frio:** nos limites que você escolher. O índice UV aparece quando é 8 ou mais.

## 6. Tarefas

<p><img src="pt/tasks.png" width="32%" alt="Aba Tarefas"></p>

A aba usa o **Mindwtr** ou o **TaskNotes**. Escolha em **Mais › Ajustes do painel**, com a aba aberta. A escolha vale em todo o Repouso.

### Mindwtr

1. No Mindwtr, ligue a sincronização por WebDAV, sem criptografia.
2. No KOReader, cadastre o mesmo servidor em **Armazenamento em nuvem**.
3. No Repouso, em **Avançado › Tarefas (Mindwtr)**, escolha o servidor e a pasta do Mindwtr.

Dá para criar, marcar **Feita ✓**, adiar para **Amanhã**, marcar os itens da lista e **Editar** o nome, o prazo, o início e a descrição. **Desfazer** fica 20 segundos na tela; só depois a mudança é enviada. Sem Wi-Fi, ela espera numa fila.

Se a tarefa mudou noutro aparelho antes do envio, vale o que está no Mindwtr, e o que você escreveu no Kindle fica na nota local **Edições do Mindwtr**.

### TaskNotes

Lê as tarefas da cópia do cofre no Kindle ([Notas](#7-notas)), com a configuração do próprio TaskNotes. Dá para criar, marcar como feita e desfazer. As recorrentes são marcadas no Obsidian.

## 7. Notas

<p><img src="pt/notes.png" width="32%" alt="Aba Notas"></p>

A aba tem duas seções: **Locais**, só no Kindle e sem configurar nada, e **Obsidian**, a cópia do seu cofre.

### Ligar o cofre do Obsidian

1. No KOReader, cadastre o servidor WebDAV (Koofr, Nextcloud…) em **Armazenamento em nuvem**. No Koofr, o endereço é `https://app.koofr.net/dav/Koofr`, com uma senha de app.
2. No Repouso, em **Avançado › Cofre do Obsidian › Servidor WebDAV**, escolha a pasta do cofre ou uma nota só. **Sincronizar agora** faz a primeira cópia.

Sem servidor, escolha a **Pasta no Kindle** e copie o cofre por cabo ou Syncthing. Para usar só as notas locais, desligue **Integração com o Obsidian**.

### Como sincroniza

- Nos dois sentidos, em segundo plano e só com o Wi-Fi já ligado. **Sincronizar ›** faz na hora.
- Se a nota mudou nos dois lados, ficam as duas: a do Kindle vira `nota (Kindle).md`.
- Uma nota vazia no Kindle não sobe: a do servidor volta. Para tirar a nota dos dois lados, use **Excluir**.
- Entram as notas `.md` até 2 MB. Imagens, arquivos `.base` e pastas ocultas ficam de fora, intactos no servidor.

### Ler e escrever

- **+ Nota:** a primeira linha é o título. O rascunho é guardado enquanto você digita; a nota é criada ao tocar em **Salvar**.
- **Nota do dia:** a de hoje, criada se faltar. No Obsidian, com a pasta, o nome e o modelo das Notas diárias.
- **Todas ›** e **Cofre ›:** todas as notas, com busca no nome e, se não achar, no texto. O cofre tem também pastas, etiquetas, fixadas e recentes.
- **Na leitura:** o toque vira a página, o toque longo edita ou seleciona texto, ○ marca a tarefa, e o alfinete põe a nota no alto da lista.
- **Anotar** acrescenta no fim do texto. **Mais… › Renomear** corrige também as ligações `[[ ]]` das outras notas.
- **Texto e desenho na mesma nota:** **Nota à mão** abre a página com o texto em cima e o espaço da caneta embaixo. Se o texto cresce, o desenho desce junto. Com o servidor do Obsidian, a imagem do desenho sobe para a pasta `Repouso` do cofre, só do Kindle para lá.
- **Ligações:** as notas a que esta leva e as que levam a ela. **+ Ligação** acrescenta uma.
- **Consultas (Dataview e Bases):** viram a linha "Consulta do Obsidian: abra no computador". A nota mantém o texto.

## 8. Nota à mão

<p><img src="pt/notebook.png" width="32%" alt="Nota à mão com um desenho"></p>

Escreva e desenhe com o dedo. Abra em **Nota à mão**, na aba Notas ou no menu, ou pela caneta do relógio de mesa. Cada uma é uma nota e aparece na lista da aba.

- **Barra:** toque numa ferramenta para usar e de novo para os ajustes dela.
- **Caneta:** caneta, lápis ou marcador, em três tamanhos. **Alisar a linha tremida** firma o traço; **Segurar para endireitar** deixa a linha reta quando você para no fim.
- **Borracha:** o traço inteiro ou só a área. **Limpar a página** pode ser desfeito; **Arquivo › Apagar esta página**, não.
- **Desfazer:** pelo botão ou com um toque de dois dedos.
- **Zoom:** pela lupa ou abrindo dois dedos, até 400%.
- **Páginas:** nas de uma nota, ‹ e › viram a página e **+** cria outra.
- **Mão apoiada:** a palma parada é ignorada.

As páginas são gravadas sozinhas em `koreader/repouso/maos`.

### Com o Ink Away

Com o [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin) instalado, as notas à mão ficam também num caderno dele, na pasta "Repouso" da biblioteca.

- Fechar a nota num lado atualiza o outro. **Sincronizar com o Ink Away agora** faz na hora.
- Se a mesma página mudou nos dois, ficam as duas versões. Apagar num lado não apaga no outro.
- Textos, imagens e preenchimentos ficam só no Ink Away.

Para usar só a do Repouso, desligue **Usar o Ink Away, se instalado**.

## 9. Notícias

<p><img src="pt/news.png" width="32%" alt="Aba Notícias"></p>

As manchetes vêm da lista do plugin [RSS Reader](https://github.com/omer-faruq/rssreader.koplugin) ou, sem ele, de `koreader/repouso/feeds.txt` ([exemplo](../exemplo/feeds.txt)). Em **Grupos**, escolha os feeds: só os marcados são baixados. **Adicionar endereço ›** põe um novo.

- **Ler:** o toque abre o texto completo, que fica guardado para ler sem internet. **Mais… › Ver as figuras** baixa as imagens.
- **Selecionar texto:** toque longo e arraste. O menu copia, traduz ou consulta o dicionário.
- **Jornal do dia:** junta as notícias num arquivo e abre no leitor, fora do histórico e das estatísticas.
- **Salvar:** grava em Markdown, em `Para ler depois`, no cofre sincronizado; sem ele, em `koreader/repouso/salvas`.
- **Limpeza automática:** em **Mais › Ajustes do painel**, com a aba aberta. As 3 mais novas de cada feed e as salvas ficam sempre.

## 10. Livros e leitura

- **Lendo agora:** capa, progresso e tempo para terminar (uma estimativa). O toque longo abre os detalhes e, se estiverem instalados, **X-Ray**, **Estudar** (Page Scrubber) e **Anotações** (Ink Away).
- **Próximas leituras:** a lista "Quero ler" do SimpleUI ou uma coleção do KOReader e, depois, sugestões: a próxima da série, o mesmo autor, os livros novos. **Hoje não** e **Nunca** tiram uma sugestão.
- **Metas:** por dia e por ano, em **Avançado › Livros e leitura**.
- **Leitura da semana:** toque nas estatísticas. Precisa do plugin Estatísticas do KOReader.
- **De outros plugins:** personagens do capítulo (X-Ray), nota do livro (Tomedown), grifos para revisar (Page Scrubber) e resumo (AI Assistant). O Repouso só lê os dados deles.

## 11. Bookshelf, SimpleUI e gestos

O Repouso não altera os arquivos nem as telas do Bookshelf e do SimpleUI.

| Cartão no Bookshelf | Mostra |
|---|---|
| Repouso | o dia, o clima, a agenda e as tarefas |
| Agenda | os próximos dias |
| Tarefas · Clima · Notícias | cada assunto sozinho |
| Contagem regressiva | quantos dias faltam |
| Nota à mão | a página mais nova |
| Nota fixada | o texto da nota fixada, inteira ou só o que falta fazer |
| Atalhos | painel, nota, tarefa nova, relógio de mesa e outros |

- **Pôr:** na lista de módulos do Bookshelf, grupo Repouso, ou em **Avançado › Cartões do Repouso no Bookshelf**.
- **Tocar:** num compromisso, tarefa ou manchete, abre aquele item, se a linha tiver altura para o dedo; no cartão Repouso, o clima e os títulos AGENDA e TAREFAS abrem as suas telas. O resto do cartão segue **Ao tocar**.
- **"TAREFAS +8":** há 8 tarefas e nenhuma coube.
- **"Agenda DOM 13 +1":** um compromisso de domingo não coube. **"DEPOIS +4":** quatro, em mais de um dia. Um **"+9"** depois da data conta o que ficou de fora.
- **Menu Iniciar do Bookshelf:** os cartões mostram até 3 itens; para mais, escolha **Itens** nos ajustes do cartão.
- **Contagem regressiva vazia:** um toque cadastra a primeira data.
- **Ajustar:** no Bookshelf, toque e segure o cartão **› Ajustes do módulo**.
- **Espaço vazio ou páginas a mais ao mudar o zoom:** ligue **Preencher a largura no Bookshelf**, na mesma lista de cartões.
- **SimpleUI › Ações rápidas** e **gestos do KOReader:** as ações do Repouso (painel, agenda, tarefa nova, notas, relógio de mesa…) aparecem na lista para você escolher.

## 12. Relógio de mesa

<p><img src="pt/desk-clock.png" width="100%" alt="Relógio de mesa, Pomodoro, uma tarefa e o clima em paisagem"></p>

Fica em **Mais › Relógio de mesa**. O Kindle não dorme com ele aberto: prefira a tomada. Abaixo de 15% de bateria, volta a bloquear.

| Botão ≡ | Opções |
|---|---|
| Estilo | Clássico ou Placas |
| Posição | Uma linha, Empilhada ou Girar |
| O que aparece | Só a hora, o próximo Compromisso ou a faixa do Dia |
| Tema | Claro, Escuro ou **Noite ›**, com o horário e o nível da luz |

- **Noite:** a luz acende no horário e no nível escolhidos, e a hora anda de 5 em 5 minutos. Ao sair, a luz volta ao que era.
- **Pomodoro** (o tomate): 25 minutos de foco, 5 de pausa e, depois de quatro focos, 15. Escolha uma tarefa de hoje ou **Só o tempo**. A tela pisca no fim de cada etapa. A pausa começa sozinha; o foco seguinte espera **Começar**. **Parar o tempo** segura a contagem.
- **Nota à mão** (a caneta): uma página para escrever, com a hora em cima.

## 13. Receitas

<p>
<img src="pt/recipe.png" width="32%" alt="Um passo da receita, com o tempo contando">
<img src="pt/tabs.png" width="32%" alt="Aba Receitas, com as três abas opcionais ligadas">
</p>

Ficam em **Mais › Receitas ›**, ou na aba própria, e abrem sem internet. Cabem até 30, em `koreader/repouso/receitas`.

### Receber do celular

1. No Kindle, toque em **Receber ›**. Aparece um código na tela.
2. Aponte a câmera do celular para ele, no mesmo Wi-Fi.
3. Na página que abre, cole o link ou o texto da receita e toque em **Enviar**.

Se a página não abrir, veja se o celular está em dados móveis, VPN ou rede de visitantes. Se um site não deixar baixar, cole o texto. A conexão não é cifrada: use um Wi-Fi de confiança. O endereço é sorteado a cada vez e só funciona com a janela aberta; ela fecha sozinha depois de 10 minutos sem uso, ao bloquear ou se o Wi-Fi cair.

### De fora de casa, pelo Koofr (opcional)

1. Com um Koofr no Armazenamento em nuvem do KOReader, toque em **Sincronizar ›**. O Repouso cria nele a pasta **Receitas**.
2. Ponha nela um `.txt` ou `.md` com o link ou a receita. No Android, o [HTTP Shortcuts](https://github.com/Waboodoo/HTTP-Shortcuts) faz isso pelo **Compartilhar**: um **PUT** para `https://app.koofr.net/dav/Koofr/Receitas/{hora}.txt`, com o texto no corpo e uma **senha de aplicativo**, nunca a principal.
3. O Kindle baixa a receita na próxima atualização, guarda e só então apaga o arquivo do Koofr.

### Cozinhar

- **Cozinhar ›** mostra um passo por vez, em letra grande. **Próximo ›** ou a metade direita avança; **‹** ou a esquerda volta. **Girar** deita a tela.
- **Ingredientes** abre a lista e volta ao mesmo passo; toque num para marcar.
- **Contar 30 min** aparece quando o passo diz um tempo, de até 3 horas. No fim, a tela pisca e mostra um aviso: o Kindle não tem som.
- **A tela fica acesa** com a receita aberta e pode dormir depois de meia hora sem toque.
- **Ao bloquear**, a tela de descanso mostra a receita ou, se não couber, o passo atual e os seguintes. O aviso do tempo só aparece quando você acorda o Kindle.

## 14. Jogos

Em **Mais › Jogos ›**, ou na aba própria: Sudoku, Tabela de Schulte e os jogos instalados como plugins do KOReader.

**Mostrar na lista ›** marca quais aparecem. Com o [Storefront](https://github.com/ultimatejimmy/storefront.koplugin) instalado, **Mais jogos no Storefront ›** abre a loja dele.

## 15. Bateria e rede

- Bloqueado, o Repouso não usa a rede: mostra o que preparou com o Kindle acordado.
- Os downloads automáticos esperam o Wi-Fi já ligado. O Repouso só liga o Wi-Fi quando você pede.
- Com a rede ruim, a espera entre as tentativas cresce até 2 horas.

| Opção | O que faz |
|---|---|
| **Economia de bateria** | relógio a cada 5 minutos e nada baixado sozinho; liga sozinha abaixo de 20% |
| **Modo viagem** | sem clima e sem downloads automáticos |
| **Painel aberto** | se o Kindle bloqueia com o painel na frente |
| Limpar a tela | segue a taxa de **Tela de tinta**, no KOReader |
| **Ver agora › Bateria** | quantos dias ela ainda dura e quanto o painel gastou |

## 16. Problemas

| O que acontece | O que fazer |
|---|---|
| Algo não atualiza | **Atualização e ajuda › Testar configuração** diz o que falhou e como resolver |
| A tela de descanso não aparece, ou o bloqueio demora | **Testes e diagnóstico › Ver diagnóstico**, logo depois de acordar. Se **Sono sem aviso** passar de 0, o Kindle dormiu sem avisar o KOReader: reinicie o KOReader e envie o relatório |
| Aparece um anúncio no lugar dela | é o Kindle com propaganda; o painel funciona |
| A tela ficou sem capas e ícones | o modo seguro ligou depois de uma falha; desligue em **Testes e diagnóstico › Modo seguro da tela de descanso**, que só aparece enquanto está ligado |
| O KOReader fecha sozinho | desligue **Usar como tela de descanso**; se continuar, a causa é outra |
| A hora ou o dia estão errados | ajuste a hora e o fuso do Kindle |
| Livros sem capa | abra a pasta uma vez no modo mosaico do KOReader |
| O Mindwtr não lê | desligue a criptografia da sincronização dele |
| Personagens não aparecem, ou só o nome deles | analise o livro antes, no X-Ray. A descrição só aparece quando vem com certeza de páginas já lidas, para não haver spoiler; no modo livro inteiro do X-Ray, só os nomes |
| Faltam cartões no Bookshelf | **Testar configuração** percebe os arquivos que faltam e oferece **Reinstalar** |
| O KOReader não abre depois de atualizar | pelo cabo, apague `koreader/plugins/repouso.koplugin` e copie a pasta da versão nova |

**Certificados HTTPS:** se o certificado de um servidor não confere, o Repouso pergunta antes de mandar a senha: **Não enviar** ou **Confiar neste servidor**. A resposta vale para aquele servidor e aquele certificado; se ele mudar, pergunta de novo. Em segundo plano, não envia nem pergunta. "Vencido" ou "ainda não vale": confira a data do Kindle.

**Pedir ajuda:** **Testes e diagnóstico › Salvar relatório** grava `koreader/repouso/repouso-relatorio.txt`, sem senhas nem endereços secretos. Se o KOReader fechou sozinho, anexe também o `koreader/crash.log`, depois de ler o que há nele.

**Trocar de Kindle:** **Exportar configurações e notas** e **Importar configurações** usam `repouso-config.lua`. Não compartilhe esse arquivo: ele pode ter os endereços dos calendários e a chave do clima (senhas não vão). As notas locais e as páginas à mão vão para `repouso-notas-AAAA-MM-DD.zip`; para tê-las de volta, copie as pastas `notas` e `maos` do zip para `koreader/repouso`.

**Limite conhecido:** o CalDAV foi testado só com respostas simuladas.

## 17. Para desenvolver

A organização do código e os testes estão no [README](../README.pt.md#como-o-código-funciona). As configurações ficam em `koreader/settings/repouso.lua`; calendários, notas locais e caches, em `koreader/repouso/`.

Outros plugins podem usar:

```lua
local R = require("pluginshare").repouso
R.show()             -- abre o painel
R.build("standby")   -- a tela de descanso, como widget
R.getEvents()        -- eventos
R.getWeather()       -- previsão guardada
R.getSuggestions()   -- livros sugeridos
```
