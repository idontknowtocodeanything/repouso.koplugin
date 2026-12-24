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
12. [Extras](#12-extras)
13. [Bateria e rede](#13-bateria-e-rede)
14. [Problemas](#14-problemas)
15. [Para desenvolver](#15-para-desenvolver)

O menu fica em **Ferramentas › Repouso (dashboard)**. Neste manual, os caminhos começam dentro dele.

## 1. Começar

**Instalar**

1. Copie a pasta `repouso.koplugin` para `koreader/plugins/` e reinicie o KOReader.
2. Abra **Configuração guiada…** e faça só os passos que usa: cidade do clima, calendário, tarefas do Mindwtr e fonte do clima.

**Atualizar:** **Atualização e ajuda › Procurar atualização**. Também há um aviso por dia, se o Wi-Fi já estiver ligado. **Voltar à versão anterior** desfaz a troca, sem internet. Configurações, calendários e notas ficam fora da pasta do plugin e não são tocados.

**O menu**

| Item | O que tem |
|---|---|
| Modelo do painel · Modelo da tela de descanso | o que aparece em cada tela |
| Ver agora | agenda, tarefas, clima, notícias, bateria e leitura |
| Notas à mão · Relógio de mesa | escrever e deixar a hora na tela |
| Atualizar tudo agora | calendários, tarefas, clima, notícias e cofre, de uma vez |
| Usar como tela de descanso · Economia de bateria · Painel aberto · Modo viagem · Tema | o essencial |
| Avançado | Calendário, Tarefas, Clima, Livros e leitura, Notícias, Cofre do Obsidian, Tela e letra, Painel e toques, Idioma e, com o Bookshelf, os cartões |
| Atualização e ajuda | atualizar, testar, diagnóstico e cópia das configurações |

Uma linha com um valor (`Meta diária: 30 min`) abre a janela do número ou troca de valor a cada toque. O toque longo explica a opção.

**Kindle com propaganda:** o sistema mostra o anúncio no lugar da tela de descanso. O painel funciona.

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

| Modelo | Variantes |
|---|---|
| **Dia** | **Com capas:** clima, agenda, tarefas, livros e grifo. **Em faixas:** relógio grande e faixas separadas por traços |
| **Livro** | o livro aberto com os detalhes, ou **só a capa** |
| **Destaque** | um **grifo**, o próximo **compromisso** ou a **nota à mão** mais nova |
| **Calendário** | o mês na grade e os próximos compromissos |

Com um modelo Dia, a última linha do menu escolhe as partes dele: **Seções do Dia com capas** ou **Faixas do Dia em faixas**. O que não cabe vira "+3".

![Dia com capas](descanso-completa.png) ![Dia em faixas](descanso-faixas.png) ![Livro](descanso-leitura.png)

![Só a capa](descanso-capa.png) ![Grifo](descanso-grifo.png) ![Compromisso](descanso-compromisso.png)

![Calendário do mês](descanso-mes.png)

### Usar o painel

![Painel claro](preview-kindle.png) ![Painel escuro](preview-kindle-escuro.png)

- **Abas:** Hoje, Semana, Tarefas, Notas, Notícias, **Mais** e **Fechar**. Toque ou deslize para os lados.
- **Mais:** atualizar, nota à mão, relógio de mesa, o modelo da página Hoje e os ajustes da página aberta.
- **Toque:** agenda, clima, tarefa ou livro abrem os detalhes; o relógio e a data abrem o mês; um dia da faixa da semana ou do mês abre os eventos e as tarefas dele.
- **Toque longo:** num livro, os detalhes; no relógio, claro ou escuro; no resto, atualiza tudo.
- **Atualizar:** toque em "atualizado 21:10", no alto, em **Mais › Atualizar agora** ou em **Atualizar tudo agora**, no menu. "Atualizado há 7 h" quer dizer que faltou Wi-Fi.
- **Voltar:** o botão com ‹ leva à lista de onde você veio; × ou um toque fora da janela volta ao painel.

![Janela Mais](popup-mais.png) ![Ajustes da página Hoje](popup-ajustes.png)

**Painel aberto** decide se o Kindle bloqueia com o painel na frente. O padrão é não bloquear na tomada.

### Opções da tela de descanso

- **Ao acordar** (**Avançado › Painel e toques**): deixa a tela alguns segundos depois de acordar, para tocar num item.
- **Altura do rodapé** (**Avançado › Tela e letra**): sobe o rodapé se ele ficar perto da borda.
- **Ver a tela de descanso agora** (**Atualização e ajuda**): mostra a tela sem bloquear.

## 3. Aparência

- **Tema:** claro, escuro, o modo noturno do KOReader, o pôr do sol ou um horário fixo.

- **Relógio do painel** (**Avançado › Tela e letra** ou nos ajustes da página Hoje): clássico, placas ou módulos, tamanho e negrito.
- **Letra** (**Tela e letra**): com serifa ou a do KOReader, em três tamanhos.
- **Contagem regressiva** (**Tela e letra**): até 8 datas. `30/12/2026 Viagem` vale uma vez; `25/12 Natal`, todo ano.
- **Calendário do mês** (**Tela e letra**): semana no domingo ou na segunda e os números das semanas.
- **Grifo do dia** (**Avançado › Livros e leitura**): de quais livros vem, o tamanho e se troca a cada bloqueio.
- **Resumo da manhã** e **Refresh completo**: em **Avançado › Painel e toques**.
- **Idioma** (**Avançado**): português, inglês ou espanhol.

## 4. Agenda

![Aba Semana](painel-semana.png) ![Janela da agenda](popup-agenda.png)

### Adicionar calendários

| Fonte | Como |
|---|---|
| Arquivo | copie os `.ics` para `koreader/repouso/` |
| Endereço | **Avançado › Calendário › Calendários por URL › Adicionar URL…** |
| Vários endereços | `koreader/repouso/calendarios.txt`, um por linha ([exemplo](../exemplo/calendarios.txt)) |
| CalDAV com senha | cadastre o servidor em **Armazenamento em nuvem** do KOReader (WebDAV) e adicione `caldav https://…` |

**Google Agenda:** no computador, **Configurações › a agenda › Integrar agenda › Endereço secreto no formato iCal**. Cole no `calendarios.txt`. Trate esse endereço como uma senha: quem o tem vê a sua agenda.

Para dar nome a um calendário, escreva `Trabalho | https://…`.

### Escolher o que aparece

Em **Avançado › Calendário**:

- **Dias à frente**, **local do evento**, **lembrete** e **atualização automática**.
- **Mostrar o calendário de cada evento:** o nome dele, quando há mais de um.
- **Calendários na tela:** sempre, nunca ou só nos dias de semana.
- **Esconder eventos por palavra** e **Esconder convites recusados**.
- **Feriados:** nacionais e do seu estado. Os da sua cidade vão em `koreader/repouso/feriados.txt` ([exemplo](../exemplo/feriados.txt)).

Repetições, fusos horários e eventos alterados do `.ics` são entendidos. Repetições por hora ou por número da semana (`BYHOUR`, `BYWEEKNO`) mostram só a primeira data.

## 5. Clima

![Janela do clima](popup-clima.png)

- **Cidade:** em **Avançado › Clima › Cidade**.
- **Fonte:** [Open-Meteo](https://open-meteo.com), sem chave, ou [Pirate Weather](https://pirateweather.net), com chave gratuita em **Chave do Pirate Weather…**. Se o Pirate Weather falhar, vale o Open-Meteo.
- **Previsão completa:** toque no clima do painel.
- **Aviso de calor e frio:** nos limites que você escolher. O índice UV aparece quando é 8 ou mais.

## 6. Tarefas

![Aba Tarefas](painel-tarefas.png) ![Uma tarefa](popup-tarefa-detalhes.png) ![Projetos](popup-projetos.png)

A aba usa o **Mindwtr** ou o **TaskNotes**. Escolha nos **Ajustes** da aba.

### Mindwtr

1. No Mindwtr, ligue a sincronização por WebDAV, sem criptografia.
2. No KOReader, cadastre o mesmo servidor em **Armazenamento em nuvem**.
3. No Repouso, **Avançado › Tarefas (Mindwtr) › Servidor do KOReader…** e escolha a pasta do Mindwtr.

Dá para criar uma tarefa, marcar **Feita ✓**, adiar para **Amanhã**, marcar os itens da lista e **Editar** o nome, o prazo, o início e a descrição. Sem Wi-Fi, as mudanças esperam numa fila e vão na ordem em que você tocou. Depois de concluir ou adiar, você volta para onde abriu a tarefa.

- **Por vir** mostra as tarefas que começam nos próximos 7 dias.
- **Tarefas com prazo na agenda** junta as duas coisas, sem repetir as que já vêm do Google Agenda.

### TaskNotes

Lê as tarefas da cópia do cofre no Kindle ([Notas](#7-notas)), com a pasta, os campos e os status da configuração do próprio TaskNotes. Dá para criar e marcar como feita. As recorrentes são marcadas no Obsidian.

## 7. Notas

A aba tem duas seções: **Locais**, só no Kindle e sem configurar nada, e **Obsidian**, a cópia do seu cofre.

![Aba Notas](painel-notas.png) ![Cofre](cofre.png) ![Uma nota aberta](cofre-nota.png)

### Ligar o cofre do Obsidian

1. No KOReader, cadastre o servidor WebDAV (Koofr, Nextcloud…) em **Armazenamento em nuvem**. No Koofr, o endereço é `https://app.koofr.net/dav/Koofr`, com uma senha de app.
2. No Repouso, **Avançado › Cofre do Obsidian › Sincronizar com WebDAV** e escolha a pasta do cofre ou uma nota só.

Sem servidor, escolha apenas a **Pasta no Kindle** e copie o cofre por cabo ou Syncthing. Para usar só as notas locais, desligue **Integração com o Obsidian**.

### Como sincroniza

- Vale nos dois sentidos, em segundo plano e só com o Wi-Fi ligado. **Sincronizar** faz na hora.
- Se a nota mudou nos dois lados, ficam as duas: a do Kindle vira `nota (Kindle).md`.
- Uma nota vazia no Kindle não sobe: a do servidor volta. Para tirar a nota dos dois lados, use **Excluir**.
- Entram as notas `.md` até 2 MB e os arquivos `.base`. Imagens e pastas ocultas ficam de fora.

### Ler e escrever

- **Área de leitura:** o toque vira a página; o toque longo edita. Tocar numa caixa ○ marca a tarefa.
- **+ Nota**, **Anotar** (uma linha com a hora, no fim da nota), **Editar** e **Excluir**. O rascunho é guardado enquanto você digita.
- **Hoje:** a nota do dia, com a pasta, o nome e o modelo das Notas diárias do Obsidian.
- **Cofre ›:** pastas, busca por nome ou texto, etiquetas, fixadas e as abertas há pouco.
- **Numa nota:** títulos, ligações, as notas que apontam para ela e o **grafo**. O toque longo seleciona texto.
- **Dataview:** blocos `LIST` e `TABLE` com `FROM`, `WHERE`, `SORT` e `LIMIT`. `TASK`, `GROUP BY` e `dataviewjs` não funcionam.
- **Bases:** arquivos `.base` como tabela ou cartões, só para ler.
- **Cofre no servidor (Wi-Fi):** lê ou exclui notas direto no servidor.

## 8. Notas à mão

Um caderno para escrever com o dedo. Abra em **Notas à mão › Abrir o caderno**, em **Mais**, no botão **À mão** da aba Notas ou no menu do relógio de mesa.

![Caderno](caderno.png) ![Caneta](caderno-caneta.png) ![Zoom](caderno-zoom.png)

- **Barra:** toque numa ferramenta para usar e de novo para os ajustes dela.
- **Caneta:** cinco tipos e seis tamanhos. O **estabilizador** alisa a linha tremida. **Segurar para endireitar** deixa reta uma linha comprida quando você para o dedo no fim.
- **Borracha:** o traço inteiro ou só a área. **Limpar a folha** apaga tudo e pode ser desfeito; **Arquivo › Apagar esta página** é definitivo.
- **Páginas:** ‹ e › viram a página; **+** cria uma nova.
- **Desfazer:** pelo botão ou com um toque de dois dedos.
- **Zoom:** pela lupa ou abrindo dois dedos, até 400%. A mãozinha move a folha.
- **Camadas:** até cinco, em **Arquivo › Camadas**.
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

![Aba Notícias](painel-noticias.png)

As manchetes vêm da lista do plugin **RSS Reader** ou, sem ele, de `koreader/repouso/feeds.txt` ([exemplo](../exemplo/feeds.txt)). Escolha os feeds no botão **Grupos**: só os marcados são baixados.

- **Ler:** o toque abre o texto completo, que fica guardado para ler sem internet. **Mais… › Ver as figuras** baixa as imagens uma a uma.
- **Selecionar texto:** toque longo e arraste, como no KOReader. O menu ao lado do trecho copia, traduz ou consulta o dicionário.
- **Jornal do dia:** junta as notícias num arquivo e abre no leitor. Não entra no histórico nem nas estatísticas.
- **Salvar:** grava a notícia como nota em Markdown, na pasta escolhida em **Avançado › Notícias** ou em `Para ler depois`, no cofre.
- **Limpeza automática:** 20 notícias por feed e 14 dias, ajustável nos **Ajustes** da aba. As salvas ficam.

## 10. Livros e leitura

![Leitura da semana](popup-leitura.png)

- **Lendo agora:** capa, progresso e tempo para terminar. O toque longo abre os detalhes, com **Hoje não** e **Nunca** para as sugestões.
- **Próximas leituras:** a lista "Quero ler" do SimpleUI ou uma coleção do KOReader e, depois, sugestões: a próxima da série, o mesmo autor, os livros novos. Ajuste em **Avançado › Livros e leitura**.
- **Metas:** por dia e por ano, em **Avançado › Livros e leitura**.
- **Leitura da semana:** toque nas estatísticas. Precisa do plugin Estatísticas do KOReader.

Com estes plugins instalados, o Repouso também mostra: personagens do capítulo (X-Ray), nota do livro (Tomedown), grifos para revisar (Page Scrubber) e resumo (AI Assistant). Ele só lê os dados deles.

## 11. Bookshelf, SimpleUI e gestos

O Repouso convive com os dois e não altera os arquivos nem as telas deles.

### Cartões no Bookshelf

| Cartão | Mostra |
|---|---|
| Repouso | o dia, o clima, a agenda e as tarefas |
| Agenda · Tarefas · Clima · Notícias | cada assunto sozinho |
| Datas | a contagem regressiva |
| Nota à mão | a página mais nova |
| Nota fixada | o texto da nota fixada na aba Notas (**Mais… › Fixar**), inteira ou só o que falta fazer |
| Atalhos | painel, nota, tarefa nova, relógio de mesa e outros |

- **Pôr:** na lista de módulos do Bookshelf, grupo Repouso, ou em **Avançado › Cartões do Repouso no Bookshelf**.
- **Ajustar:** no Bookshelf, toque e segure o cartão **› Ajustes do módulo**. Em Tarefas, **Ao tocar** pode ser **marcar como feita**.
- **Tamanho:** o cartão ocupa a célula inteira, em qualquer zoom.
- **Espaço vazio ou páginas a mais ao mudar o zoom:** ligue **Preencher a largura no Bookshelf**, na mesma lista de cartões. Os cartões do painel de cima, também os que não são do Repouso, ocupam a largura toda na mesma proporção e ficam numa página só quando cabem. A arrumação guardada só muda se você mudar algo no editor do Bookshelf.
- No modo lista do Bookshelf, os cartões aparecem só no painel de cima.

### SimpleUI e gestos

- **SimpleUI › Ações rápidas:** Repouso, Agenda, Clima, Notícias, Tarefas, Nova tarefa, Leitura e Livro atual.
- **Gestos do KOReader:** as ações começam por "Repouso:". São elas: painel, agenda, previsão, notícias, tarefas, nova tarefa, leitura da semana, livro em leitura, nota à mão, relógio de mesa e atualizar.

## 12. Extras

**Relógio de mesa** (**Mais › Relógio de mesa**): a hora na tela toda. O Kindle fica acordado, então prefira a tomada. Abaixo de 15% de bateria, ele volta a bloquear. Tocar numa tarefa ou num compromisso abre o item; na data, o calendário; no clima, a previsão. Em paisagem, tudo abre em duas colunas e volta à hora sozinho depois de 5 minutos sem toque. Para editar uma tarefa, use o relógio em pé.

**Bateria:** com o relógio aberto fora da tomada por meia hora ou mais, **Testar configuração** mostra quanto ele gasta por hora.

![Relógio de mesa](relogio-mesa.png)

O botão ≡, no canto de cima, abre o menu:

| Linha | Opções |
|---|---|
| Estilo | Clássico ou Placas |
| Posição | Uma linha, Empilhada (horas em cima, minutos embaixo) ou Girar |
| O que aparece | Só a hora, o próximo Compromisso ou a faixa do Dia |
| Tema | Claro, Escuro ou **Noite ›**, com o horário e o nível da luz |
| Pomodoro | 25 minutos de foco, 5 de pausa e, depois de quatro focos, 15 |
| Nota à mão | uma folha para escrever, com a hora em cima |

**Pomodoro:** mostra em número grande os minutos que faltam e, embaixo, a primeira tarefa em foco de hoje (ou, sem foco, a primeira do dia). O Kindle não tem som, então o fim de cada etapa faz a tela piscar (numa nota à mão, só a faixa da hora). A pausa começa sozinha; o foco seguinte espera um toque em **Começar**, no relógio. **Parar o Pomodoro**, no menu, pergunta antes; sair do relógio encerra a contagem.

**Nota à mão:** abre a página de hoje do caderno, ou uma nova se ela não couber inteira na posição do relógio. As ferramentas são as da [seção 8](#8-notas-à-mão): o botão de baixo, com o ícone da ferramenta em uso, mostra a barra. A hora muda na faixa de cima sem mexer na folha; com o Pomodoro ligado, aparecem ali os minutos que faltam. **Fechar** grava e volta ao relógio.

Com **Noite ligada**, o relógio apaga a luz de dia e a acende à noite no nível escolhido. Se você mudar a luz à mão, ela fica assim até a troca seguinte. Ao sair do relógio, ela volta ao que era.

## 13. Bateria e rede

- Bloqueado, o Repouso não usa rede nem disco: mostra o que preparou com o Kindle acordado.
- Os downloads automáticos esperam o Wi-Fi já ligado. O Repouso só liga o Wi-Fi quando você pede.
- Com a rede ruim, a espera entre as tentativas cresce até 2 horas.

| Opção | O que faz |
|---|---|
| **Economia de bateria** | relógio a cada 5 minutos e nada baixado sozinho; liga sozinha abaixo de 20% |
| **Modo viagem** | sem clima e sem downloads automáticos |
| **Ver agora › Bateria** | quantos dias ela ainda dura e quanto o painel gastou |

## 14. Problemas

| O que acontece | O que fazer |
|---|---|
| Algo não atualiza | **Atualização e ajuda › Testar configuração** diz o que falhou e como resolver |
| A tela de descanso não aparece | **Testes e diagnóstico › Diagnóstico da tela de descanso**, logo depois de acordar |
| O bloqueio demora | **Testes e diagnóstico › Medir a velocidade do bloqueio** |
| A tela ficou sem capas e ícones | o **Modo seguro** ligou depois de uma falha; desligue em **Testes e diagnóstico** |
| O KOReader fecha sozinho | **Pausar a tela do Repouso**; se continuar fechando, a causa é outra |
| A hora ou o dia estão errados | ajuste a hora e o fuso do Kindle |
| Livros sem capa | abra a pasta uma vez no modo mosaico do KOReader |
| O Mindwtr não lê | desligue a criptografia da sincronização dele |
| Personagens não aparecem | analise o livro antes, no X-Ray |
| O KOReader não abre depois de atualizar | pelo cabo, apague `koreader/plugins/repouso.koplugin` e copie a pasta da versão nova |

**Certificados HTTPS:** **Testar configuração** também diz se o certificado do GitHub e dos seus servidores WebDAV confere. Um servidor que já conferiu e deixa de conferir é parado antes de receber a sua senha; **Testar configuração** explica e pergunta se você quer usá-lo assim mesmo. Um certificado que nunca conferiu (feito por você, por exemplo) só gera o aviso. Se aparecer "vencido" ou "ainda não vale", confira a data do Kindle: isso não bloqueia nada.

**Pedir ajuda:** **Testes e diagnóstico › Salvar relatório para enviar** grava `koreader/repouso/repouso-relatorio.txt`, sem senhas nem endereços secretos.

**Trocar de Kindle:** **Exportar configurações** e **Importar configurações** usam `repouso-config.lua`. Não compartilhe esse arquivo, que pode ter os endereços dos calendários e a chave do clima. As senhas não vão nele.

**Limites:** o CalDAV foi testado só com respostas simuladas. O tempo para terminar um livro é uma estimativa.

## 15. Para desenvolver

### Arquivos

As configurações ficam em `koreader/settings/repouso.lua`; calendários, notas locais e caches, em `koreader/repouso/`.

| Parte | Arquivos |
|---|---|
| Início e menu | `main.lua`, `repouso_menu*.lua`, `repouso_defaults.lua`, `repouso_settings.lua` |
| Tela de descanso | `repouso_lock.lua`, `repouso_context.lua`, `repouso_modes.lua` |
| Painel e desenho | `repouso_screen.lua`, `repouso_view*.lua`, `repouso_popup.lua`, `repouso_panels*.lua` |
| Agenda e clima | `repouso_icsparser.lua`, `repouso_calendarstore.lua`, `repouso_caldav.lua`, `repouso_holidays.lua`, `repouso_weather.lua` |
| Tarefas | `repouso_mindwtr*.lua`, `repouso_mwqueue.lua`, `repouso_tasknotes.lua` |
| Notas | `repouso_vault*.lua`, `repouso_notedraft.lua`, `repouso_markdown.lua` |
| Notas à mão | `repouso_handnote*.lua` |
| Relógio de mesa | `repouso_stand*.lua` |
| Notícias | `repouso_rss.lua`, `repouso_digest.lua`, `repouso_saved.lua` |
| Livros | `repouso_bookadvisor.lua`, `repouso_tbr.lua`, `repouso_xray.lua`, `repouso_notes.lua` |
| Bookshelf e SimpleUI | `repouso_cards*.lua`, `repouso_bookshelf.lua`, `repouso_shelffill.lua`, `bookshelf_modules/`, `repouso_simpleui.lua` |
| Rede e segurança | `repouso_http.lua`, `repouso_sync.lua`, `repouso_bg.lua`, `repouso_updater.lua`, `repouso_safe.lua` |
| Textos | `repouso_i18n*.lua` |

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
