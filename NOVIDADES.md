# Novidades do Repouso

## 7.2.0
O que você pediu: tirar a seção "Dos seus plugins" da página Notas, melhorar a área de leitura e a navegação pelo cofre, consertar as seleções que não funcionavam, e uma versão dedicada ao Obsidian com ideias de outros plugins (citados no README).
- **Seleções que não respondiam**: com **Toques na tela** desligado, os botões da página Notas (**Abrir ›**, **+ Anotar**, **Cofre**, **Sincronizar** e o toque na nota já escolhida) eram ignorados. Agora sempre respondem, como as abas. E **Na página Notas** (no navegador do cofre) só funcionava com as 12 notas mais recentes; agora qualquer nota com cópia no Kindle vai para a área de leitura e aparece marcada (▸) na lista.
- **Página Notas mais limpa**: sem a seção dos outros plugins (eles continuam na linha do painel e no menu). A área de leitura ganhou o espaço. Em cima, **+ Nova**, **Hoje** (a nota do dia), **Cofre ›** e **Sincronizar**. As notas **fixadas** aparecem primeiro na lista, com ★.
- **Marcar tarefas na área de leitura**: um toque numa caixa "○" da nota marca a tarefa ("✓") e grava na nota; outro toque desmarca. O resto da área continua abrindo a edição.
- **Cofre no Kindle, sem Wi-Fi**: **Cofre ›** abre agora a cópia do cofre no Kindle, na hora e sem rede. No alto, o caminho ("Cofre › Projetos") e quantas pastas e notas há; as pastas mostram quantas notas têm. Na raiz, as **fixadas** e as **abertas há pouco** vêm primeiro. **‹ Acima** volta à página da lista onde você estava. Botões: **Buscar**, **+ Nova aqui** (a nota nasce na pasta aberta), **Ordem** (recentes ou nome, fica guardada), **Hoje** e **No servidor** (o navegador do servidor de antes, que precisa do Wi-Fi). Tocar numa nota abre a nota no Kindle, e **‹ Voltar** volta à pasta.
- **Buscar no cofre**: pelo nome (na hora; sem diferença de acentos nem maiúsculas) ou **pelo nome e pelo texto** (lê as notas, com um limite de tempo e de notas), com o trecho onde a palavra aparece.
- **A nota, por dentro**: a janela da nota ganhou uma linha de cima com **Títulos** (a lista dos # da nota; o toque abre na página dele), **Ligações** (as [[ligações]] da nota, que abrem a nota ligada, e, quando você pede, as notas que apontam para esta), **☆ Fixar** e **Na página**. As caixas "○" também se marcam com um toque aqui. O subtítulo mostra a pasta.
- **Nota do dia**: **Hoje** abre a nota de hoje do plugin Notas diárias do Obsidian, na pasta e no formato dele. Se ela ainda não existe, é criada com o **modelo** escolhido no Obsidian (com {{date}}, {{time}} e {{title}} preenchidos).
- **Navegador do servidor**: também volta à página onde você estava, tem **No Kindle** (abre a cópia, com anotar, títulos e ligações) e os botões em duas linhas.
- **Ajustes da página Notas**: **Navegar no cofre**, **Buscar no cofre** e **Nota do dia**; o do servidor virou **Navegar no servidor**.
- **Voltar à versão anterior mais limpo**: ao voltar, os arquivos que só a versão mais nova tinha saem da pasta do plugin (continuam guardados, para voltar de novo).

## 7.1.1
O que você pediu: uma nova bateria de testes de estabilidade. A simulação agora também conta cada arquivo gravado, renomeado ou apagado com o Kindle bloqueado, e cobre as funções da 7.1 (rascunho ao bloquear, Salvar e nova, jornal com 300 notícias, limpeza diária, relógio do painel, exclusão no cofre). Achou um ponto, corrigido aqui.
- **Registro sem gravar no bloqueio**: se um download automático parava porque o Kindle bloqueou, a linha "Kindle bloqueado" ia para o arquivo de registro naquele momento, com o Kindle já dormindo. Agora, do bloqueio até acordar, as linhas do registro esperam na memória (no máximo 50) e vão para o arquivo juntas, logo depois de acordar.

## 7.1.0
O que você pediu: a limpeza automática das notícias, o salvamento automático das notas e as melhorias e sugestões da bateria de testes. As ideias vieram de outros plugins, citados no README.
- **Limpeza automática das notícias**: cada feed guarda no máximo 20 notícias (as mais novas), e as com mais de 14 dias saem. As 3 mais novas de cada feed sempre ficam, para um feed parado não sumir. Os textos completos de notícias que saíram e os restos de gravações interrompidas são apagados. Uma vez por dia, com o Kindle acordado, a mesma limpeza roda sem rede e tira também as marcas de "lida" de notícias que já saíram. Em **Ajustes** da página Notícias, grupo **Limpeza automática**: um toque troca o limite (10, 20 ou 40 por feed) e a idade (7, 14, 30 dias ou nunca). As notícias salvas no Obsidian não são tocadas. Ideia do QuickRSS e do E-Ink Feeder.
- **Rascunho automático das notas**: em **Anotar** e **Editar**, o texto vai para um rascunho no Kindle 3 segundos depois de você parar de digitar (não a cada tecla, e sem sincronizar a cada vez). Se o KOReader fechar, a bateria acabar ou a janela fechar sem salvar, o texto volta na próxima vez que você abrir a mesma nota, com o aviso "Rascunho recuperado". **Salvar** grava a nota e apaga o rascunho; no editor, **Descartar** volta ao texto salvo. **Cancelar** virou **Fechar** (o texto fica como rascunho). Rascunhos esquecidos somem depois de 30 dias. Com o Kindle bloqueado, nada é gravado. Ideia do Fleeting Notes.
- **Salvar e nova**: em Anotar, grava e já abre outra anotação em branco.
- **Barra de Markdown**: uma linha de botões em cima do teclado, para negrito (B), itálico (I), título (#), lista (•), caixa de tarefa (☐) e ligação ([[ ]]). O cursor fica no lugar certo, e lista e caixa começam uma linha nova se precisar.
- **Jornal do dia**: botão na janela Notícias. Junta as notícias mostradas (até 40) num arquivo com índice e abre no leitor do KOReader, com páginas, dicionário, grifos e o tamanho de letra de sempre. Usa o texto completo já baixado ou, sem ele, o resumo do feed. Não usa a rede; o jornal de outro dia é apagado. Ideia do E-Ink Feeder e do Deckle.
- **Só baixa o que mudou**: agendas (.ics) e feeds guardam a "impressão" da última resposta (ETag e Last-Modified). Na próxima vez, o servidor responde "não mudou" sem mandar o arquivo de novo. Menos dados, menos tempo de Wi-Fi e, na agenda, nem regrava o arquivo nem reprocessa os eventos.
- **Menos gravações no disco**: os carimbos de hora (última busca de notícias e agendas, última verificação de versão) ficam na memória e vão para o disco juntos, alguns minutos depois ou ao sair do KOReader. Na simulação, de 26 para 18 gravações por dia.
- **Relógio do painel**: em **Ajustes** da página Hoje, um toque troca o relógio do painel aberto entre a cada 1, 5 ou 15 minutos (menos redesenhos, menos bateria). Com a economia de bateria ligada, no mínimo 5.
- **Excluir nota sincronizada pelo navegador do cofre** (você pediu durante esta versão): a nota aberta no navegador do cofre (Ajustes da página Notas › Navegar no cofre) tem o botão **Excluir**. Com confirmação, ela sai do servidor na hora e, se tem cópia no Kindle, da cópia também; o Obsidian tira a nota na próxima sincronização dele. Se o servidor recusar, nada muda no Kindle e o motivo aparece. Na página Notas, o **Excluir** da 7.0.4 continua: sai do Kindle na hora e do servidor na próxima sincronização (já em seguida, com o Wi-Fi ligado).
- **Correções**: a atualização pedida por você também para quando o Wi-Fi cai no meio (antes esperava o tempo-limite de cada etapa); um feed sem nome não derruba mais a busca das notícias.

## 7.0.7
O que você pediu: uma bateria de testes de estabilidade, procurando pouco gasto de bateria e de rede, erros, interferências e sobreposições. Uma simulação de vários dias (acordando a cada 30 min, um dia sem Wi-Fi, um com a rede falhando, um lendo, o painel aberto por 2 h e 5000 ações ao acaso) achou quatro pontos, corrigidos aqui.
- **Nada gravado no bloqueio**: duas gravações no disco ainda aconteciam ao bloquear: a lista de agendas conhecidas (quando aparecia uma agenda nova) e o consumo do painel aberto. Agora as duas ficam para depois de acordar.
- **Wi-Fi caiu no meio**: a fila automática (agenda, clima, notícias, cofre) seguia pedindo mesmo com o Wi-Fi já desligado, e cada pedido esperava o tempo-limite. Agora ela para na hora; as notícias em segundo plano também param se o Kindle bloquear, e tentam de novo na próxima atualização.
- **Rede ruim por muito tempo**: com a rede falhando a cada despertar, o Repouso tentava de novo toda vez (cerca de 48 pedidos por dia). Agora, depois de duas quedas seguidas, espera cada vez mais: 15 min, 30 min, 1 h, até 2 h (cerca de 15 pedidos por dia). A primeira resposta do servidor zera a espera. A atualização pelo toque longo continua na hora.
- **Resultado medido**: acordando a cada 30 min por 3 dias, sem nenhum pedido de rede com o Kindle bloqueado, sem ligar o Wi-Fi por conta própria, sem gravação no disco durante o bloqueio e com a memória estável (cerca de 2 a 3 MB) em 10 dias simulados.

## 7.0.6
O que você pediu: o TaskNotes funcionando com o cofre sincronizado, as pastas aparecendo no navegador do servidor, Markdown na janela das tarefas, as manchetes opcionais no Almanaque e a ficha de sol, lua, estação e feriado dinâmica.
- **Pastas do Koofr**: o Koofr marca as pastas de um jeito (`<D:collection xmlns:D="DAV:"/>`, com atributo) que o Repouso não reconhecia. Por isso o navegador do cofre mostrava "0 pastas" e contava as pastas como "arquivos que não são notas", e a sincronização nunca entrava nelas: nem na `.obsidian` nem na pasta das tarefas do TaskNotes. Agora a pasta é reconhecida por qualquer forma de marcação, pelo tipo "directory" ou pela barra no fim do endereço. Vale para o navegador, a sincronização, a busca da raiz do cofre e o seletor de pastas.
- **TaskNotes de primeira**: se a configuração do TaskNotes chega na sincronização e aponta outra pasta de tarefas, o Repouso faz mais uma rodada logo em seguida, e as tarefas já aparecem.
- **Markdown nas tarefas**: a janela de uma tarefa do TaskNotes mostra o texto da nota, e a descrição do Mindwtr vem desenhada: títulos maiores, listas com recuo e marcador, caixas de seleção (○ e ✓), citações e avisos do Obsidian com filete, código em fonte fixa, linhas e tabelas simples. Links, `[[ligações]]`, negrito, itálico e comentários aparecem como texto limpo. As notas (página Notas e navegador do cofre) usam o mesmo desenho.
- **Almanaque dinâmico**: a ficha muda com a hora. O **sol** diz o que vem a seguir (de madrugada, quando nasce e em quanto tempo; de dia, quando se põe e se os dias estão crescendo ou encurtando; à noite, quando se pôs e quando nasce amanhã). A **lua** voltou: aparece à noite e nas luas cheia e nova, com a fase e quantos dias faltam para a próxima cheia ou nova. A **estação** e o **feriado** sobem quando estão perto (o feriado da semana mostra o dia da semana). O mais importante agora vem primeiro.
- **Cada linha é opcional**: em **Ajustes** da página Hoje, o grupo **Almanaque** liga e desliga **Sol**, **Lua**, **Estação do ano**, **Próximo feriado** e **Manchetes das notícias**. Valem para a tela de descanso e o painel, e trocar de modo não muda mais essas escolhas.

## 7.0.5
O que você pediu: a opção de manchetes de notícias (RSS) no modo da tela de descanso mais adequado.
- **Manchetes no Almanaque**: o Almanaque já é o "jornal do dia" (data, clima, sol, estação, feriado, agenda e trecho). Agora ele também mostra, depois da agenda, as 3 manchetes mais novas dos seus grupos de notícias, com o feed e a hora em letra pequena. Aparece na tela de descanso e no painel no modo Almanaque. Um toque abre a notícia.
- **Sem custo no bloqueio**: as manchetes vêm das notícias já baixadas; ao bloquear, o Repouso só usa o que está na memória, sem rede nem disco.
- **A opção**: em **Ajustes** da página Hoje (**Almanaque › Manchetes das notícias**) ou da página Notícias (**Manchetes no Almanaque**). Vem ligada se você tem grupos de notícias escolhidos.

## 7.0.4
O que você pediu: o TaskNotes e a configuração do cofre funcionando, excluir nota na página Notas, os modos Capa, Almanaque e Calmo no painel e as referências dos plugins usados como base.
- **Cofre com a nota numa subpasta**: ao escolher "Só a nota" dentro de uma subpasta do cofre, o Repouso sincronizava só aquela subpasta, e a pasta do TaskNotes e o `.obsidian` (que ficam na raiz) nunca chegavam ao Kindle. Agora, na primeira sincronização, ele acha a raiz do cofre (a pasta com `.obsidian`) e passa a sincronizar a partir dela; a cópia da nota muda de lugar junto, sem perder anotações. Não precisa escolher de novo.
- **TaskNotes na página Tarefas**: escolher TaskNotes nos Ajustes da página não era respeitado enquanto a pasta das tarefas não tinha chegado (a página voltava a pedir o Mindwtr). Agora vale na hora, com um aviso para sincronizar. Sem escolha, o TaskNotes encontrado no cofre vem antes do Mindwtr. As notas das tarefas não aparecem mais na lista da página Notas.
- **Excluir nota**: botão **Excluir** na janela da nota e no editor que abre ao tocar no texto da página Notas, com confirmação. Sai do Kindle na hora e do servidor na próxima sincronização; se a nota mudou no Obsidian nesse meio-tempo, a versão de lá volta. Sem rede, espera a próxima.
- **Capa, Almanaque e Calmo no painel**: no painel esses modos só escolhiam as seções, então Capa ficava igual ao Leitura, e Almanaque e Calmo pareciam o painel comum. Agora a página Hoje do painel usa o modelo de cada um (a capa grande; o Almanaque; o trecho grifado grande), com as abas embaixo e a hora de agora. As outras páginas continuam iguais.
- **Pasta no Kindle**: o item dos Ajustes da página Notas se chamava "Pasta ou nota no Kindle", mas só escolhe a pasta (a nota se escolhe no servidor).
- **README**: nova seção com as referências dos plugins e serviços usados como base e parâmetro (KOReader, SimpleUI, Obsidian, TaskNotes, Mindwtr, Tomedown, RSS Reader, Page Scrubber, X-Ray, Reading Insights, AI Assistant, SuspendHack, Customisable Sleep Screen, Open-Meteo, Pirate Weather, Koofr).

## 7.0.3
O que você pediu: as tarefas do plugin TaskNotes do Obsidian, com uma nota para as anotações e as tarefas seguindo o TaskNotes.
- **TaskNotes**: o Repouso lê as tarefas do TaskNotes na cópia do cofre no Kindle (uma nota por tarefa, com status, prazo e data marcada no cabeçalho). A pasta das tarefas, como uma nota vira tarefa (etiqueta ou propriedade), os nomes dos campos e quais status contam como feitos vêm da configuração do próprio TaskNotes; sem ela, os padrões dele (pasta TaskNotes/Tasks, etiqueta task, status done).
- **Página Tarefas pelo TaskNotes**: sem o Mindwtr, a página Tarefas mostra o TaskNotes: **Para hoje** (as atrasadas primeiro), **Próximas datas** e **Sem data**. Com os dois, escolha nos **Ajustes** da página (Mindwtr ou TaskNotes). **+ Nova tarefa** cria a nota da tarefa na pasta do TaskNotes, como ele mesmo cria; um toque numa tarefa mostra prazo, data marcada, prioridade e projeto, com **Feita** e **Ver a nota**.
- **Feita**: grava na nota o status de feita e a data de conclusão; a sincronização leva ao Obsidian. As tarefas recorrentes ficam para marcar no Obsidian (o TaskNotes calcula a próxima vez).
- **Uma nota para anotações, outra para as tarefas**: com o cofre sincronizado em **uma nota só** (a das anotações da página Notas), a sincronização traz junto a pasta das tarefas do TaskNotes e a configuração dele, e nada mais do cofre.
- **Dos seus plugins**: a linha do painel mostra "TaskNotes: 3 para hoje (1 atrasada)", e a janela lista as tarefas de hoje.

## 7.0.2
O que você pediu: um modo para o painel e outro para a tela de descanso; a nota abrir para editar ao tocar; a faixa da semana na página Semana; projetos opcionais na página Tarefas; o cofre inteiro do Koofr numa janela; páginas do painel mais caprichadas; e menos gasto de bateria.
- **Modos separados**: o painel e a tela de descanso têm cada um o seu modo. No menu: **Modo do painel** e **Modo da tela de descanso**; no painel, a janela **Ajustes** da página Hoje mostra os dois (toque para escolher). No **Automático**, cada tela tem o seu modo de cada horário (por exemplo: Calmo à noite na tela de descanso e Agenda no painel). Ao atualizar, o modo que você usava vale para as duas telas.
- **Tocar no texto da nota edita**: na página Notas, um toque no texto da área de leitura abre a nota no teclado para editar. Nota grande demais para o teclado: abre o **Anotar** (uma linha no fim). **Abrir ›** continua mostrando a nota inteira.
- **Cofre no servidor**: **Cofre ›** na página Notas (e **Navegar no cofre** nos Ajustes da página e no menu do cofre) abre o cofre inteiro do Koofr (ou de outro WebDAV), pasta por pasta, como o navegador do Armazenamento em nuvem. Toque numa pasta para entrar, em **‹ Acima** para voltar e numa nota para ler. A nota que já tem cópia no Kindle pode ir para a página Notas. Só leitura: nada é gravado no servidor.
- **Faixa da semana na página Semana**: os 7 dias no alto, com o número do dia e um ponto por compromisso (até 3); hoje em destaque. Desligue em **Ajustes › Faixa da semana no alto**.
- **Projetos opcionais**: **Ajustes › Projetos nesta página**, na página Tarefas.
- **Páginas do painel**: um respiro entre os grupos da página Tarefas e entre os dias da página Semana; na página Notas, **+ Anotar · Cofre › · Sincronizar** numa linha.
- **Bateria**: com uma janela por cima do painel (do Repouso, do SimpleUI ou do KOReader), o painel não remonta mais a tela a cada minuto à toa; remonta uma vez quando a janela fecha. E o "sempre acordado" só segura o Kindle acordado com o painel na frente (uma janela esquecida por cima deixa o Kindle dormir).

## 7.0.1
O que você pediu: no modo Automático, escolher o modo de cada horário; e os ajustes de cada página do painel dentro da própria página.
- **Modo de cada horário**: no Automático, escolha o modo da madrugada, da manhã, da tarde e da noite (de início: Calmo, Agenda, Completo e Leitura). No menu, em **Modo › Modo de cada horário**; no painel, em **Ajustes** na página Hoje, que mostra os quatro horários quando o Automático está escolhido. A troca vale na hora, também para a tela de descanso.
- **Ajustes de cada página**: a aba **Ajustes** abre os ajustes da página que está na tela:
  - **Hoje**: o modo (e o modo de cada horário), os grupos de tarefas e o painel (fechar com um toque fora, resumo da manhã).
  - **Semana**: feriados, calendário de cada evento, convites recusados, tarefas com prazo na agenda e atualizar os calendários.
  - **Tarefas**: nova tarefa, projetos, atualizar as tarefas e tarefas com prazo na agenda.
  - **Notas**: a pasta ou nota no Kindle, o servidor WebDAV e sincronizar agora.
  - **Notícias**: os grupos de feeds (toque para ligar ou desligar) e atualizar as notícias.

## 7.0.0
O que você pediu: cada modo com as suas informações, menos opções, menus mais claros, as notas visíveis no painel antes de abrir e o modo Automático conforme a hora do dia.
- **Modos**: a escolha principal agora é o **Modo** (no topo do menu e na janela Ajustes do painel). Cada um decide o que aparece na tela de descanso e no painel:
  - **Completo**: tudo nas duas telas (clima, agenda, tarefas, livros, sua leitura e trecho do dia).
  - **Leitura**: o livro aberto no descanso; livros e sua leitura no painel, sem tarefas.
  - **Agenda**: compromissos em letra grande no descanso; tarefas em destaque e agenda no painel.
  - **Almanaque**: data, sol, estação e feriado; painel sem números.
  - **Capa**: a capa do livro, grande; painel como no Leitura.
  - **Calmo**: um trecho grifado no descanso; painel sem metas nem números.
  - **Automático**: troca o modo inteiro conforme a hora: Calmo de madrugada, Agenda de manhã, Completo à tarde e Leitura à noite.
- **Menos opções**: saíram do menu as listas "O que aparece" do painel e da tela de descanso, as opções de cada modelo, o modelo por horário e os ajustes que só mudavam o que aparece (resumo sob a data, tarefas em destaque, tarefas ao lado do clima, só a agenda de hoje, gráfico de 12 horas). O menu caiu de cerca de 340 para 260 itens.
- **Menu mais claro**: Abrir o painel, **Modo**, Ver agora, os essenciais (tela de descanso, economia de bateria, painel aberto, modo viagem, tema), Configuração guiada, Avançado e Atualização e ajuda. A aparência ficou em grupos: Metas de leitura, Relógio e letra, Toques, Bateria e rodapé, Painel.
- **Notas no painel, sem abrir**: a página Notas mostra a nota numa área de leitura, uma página por vez, com **▲ Acima**, **Abaixo ▼** e **Abrir ›**. Numa pasta, toque num título para ver o texto dele na área; toque de novo para abrir. Numa nota só, a área começa pelas anotações mais recentes.
- **Ao atualizar**: o Repouso escolhe o modo mais parecido com o que você usava. As seções desmarcadas à mão passam a seguir o modo.
- **Correções e otimização**: a tela de descanso do Automático acerta as seções mesmo se o Kindle bloquear na virada de uma parte do dia (sem gravar nada no bloqueio); a lista de notas não lê mais o começo de cada arquivo; o "(agora …)" do Automático aparece traduzido em inglês e espanhol.

## 6.6.8
O que você pediu: tirar Foco e Caixa de entrada do painel, na página Hoje.
- **Grupos de tarefas na página Hoje**: a janela **Ajustes do painel** tem agora a parte **Tarefas na página Hoje**, com Foco, Para hoje, Caixa de entrada, Próximas ações e Próximos prazos. Desmarque os que não quer ver: eles saem das tarefas em destaque, da lista que ocupa o lugar da agenda e das tarefas ao lado do clima. A página **Tarefas** continua com a lista inteira, e a tela de descanso não muda.
- **Tarefas desmarcada vale também para o destaque**: com **Painel com as tarefas em destaque** ligado, desmarcar **Tarefas** em "O que aparece no painel" não tirava a lista do painel. Agora tira. O próprio destaque também pode ser ligado e desligado na janela de Ajustes.

## 6.6.7
O que você pediu: os ajustes do painel numa janela flutuante, e o painel que não mudava ao desmarcar itens de "O que aparece no painel".
- **Ajustes do painel numa janela flutuante**: a aba **Ajustes** abre agora uma janela no estilo das outras do Repouso (Clima, Tarefas), por cima do painel, no lugar do menu suspenso. Ela lista o que aparece no painel (Clima, Agenda, Semana, Tarefas, Livros, Sua leitura…) e os ajustes do painel (barras ou cartões, fechar com um toque fora, resumo da manhã). Um toque liga ou desliga na hora; o painel por baixo é redesenhado em seguida, e a janela continua aberta para o próximo ajuste. **Mais ajustes…** abre o menu completo do Repouso, como antes.
- **O painel muda de verdade**: o painel compara cada montagem com a anterior e, quando só o relógio parecia mudar, atualizava na tela de tinta apenas a faixa do relógio. Se a mudança feita no menu não alterasse nenhum texto que essa comparação via, o resto da tela continuava mostrando o painel antigo. Agora qualquer ajuste trocado faz a tela toda ser atualizada uma vez.

## 6.6.6
O que você pediu: o capítulo, o último grifo, a previsão da noite e o compromisso de amanhã ao lado da capa; a Hora de ler só na tela de descanso; os ajustes dentro do painel; e o SimpleUI que abria por cima da atualização.
- **Ao lado da capa** (modelo Leitura e Hora de ler), nesta ordem e só o que couber na altura da capa:
  - **Capítulo** e quanto falta nele, agora também com o livro fechado: o Repouso guarda o capítulo ao fechar o livro (e enquanto você lê), porque fora do livro o sumário já não está aberto.
  - **Esta noite** (ou **Próximas horas**, de dia): a temperatura das próximas 6 horas e a chuva ("22° → 18° · chuva às 23h").
  - **Amanhã**: o primeiro compromisso ("Amanhã: 08:00 Reunião"). Fica de fora na Hora de ler, como o resto da agenda.
  - **Seu último grifo** deste livro, no lugar do trecho do dia (o mais recente pela data). Sem grifos no livro, volta o trecho do dia.
- **A Hora de ler não muda mais o painel**: no horário escolhido, só a tela de descanso esconde a agenda e as tarefas. O painel, aberto por você, fica inteiro.
- **Ajustes no painel**: uma aba nova, **Ajustes**, antes do Fechar, abre o menu do Repouso por cima do painel. Ao fechar, o painel já aparece com as mudanças.
- **Atualização**: durante o download a tela fica parada; um toque feito nela esperava na fila e, no fim, caía na tela de baixo (o botão de configurações do SimpleUI abria por cima do aviso de reinício). Agora os toques são ignorados durante o download e até 1 segundo depois.

## 6.6.5
O que você pediu: as estatísticas em barras no painel, nada de estatísticas na tela de descanso e o espaço vazio ao lado da capa preenchido.
- **Sua leitura em barras no painel**: no lugar dos três cartões, a página Hoje mostra de novo a semana em barras (os minutos de cada dia, a linha da meta e hoje em destaque), com "17 min hoje · 4 dias seguidos · meta 30 min" na mesma linha do rótulo. As barras são baixas, para a agenda continuar inteira. Quem prefere os cartões escolhe em **Tela e aparência › Painel › Sua leitura no painel**.
- **Sem estatísticas na tela de descanso**: Estatísticas de leitura agora começam desmarcadas na lista **O que aparece na tela de descanso** (e saem uma vez de quem já usava). Com isso somem as barras, os números, o "faltam ~10 h" e o "Neste livro". Quem quiser de volta marca o item na lista.
- **Hora de ler: o trecho do dia ao lado da capa**: o espaço em branco à direita da capa, embaixo da porcentagem, recebe o **Trecho do dia** (até 8 linhas, cortado na altura da capa, com o livro e o autor embaixo). Ele não se repete no pé da tela. Se a capa for baixa ou o capítulo já ocupar o espaço, o trecho fica embaixo, como antes.

## 6.6.4
- **Próximas leituras com o título inteiro**: no modelo Leitura, quando cada livro ocupa uma linha ("Título — Autor"), o título podia ir só até 45% da linha e era cortado ("Uma lembrança chamada I…"). Agora o título usa a linha inteira; o autor encolhe em palavras inteiras ou sai. Os personagens do X-Ray continuam como antes (o nome cede espaço para o papel).
- **Leitura sem as estatísticas**: com **Estatísticas de leitura** desligadas, a capa usa o espaço delas (até metade da altura, antes um terço), e Capítulo e Neste livro cabem ao lado dela. Antes, o espaço sobrava entre os blocos.
- **Mais seguro**: a medida da coluna ao lado da capa (6.6.3) funciona também numa versão do KOReader sem a função que apaga a medida guardada; antes, ali o livro sumia do modelo.

## 6.6.3
- **Leitura: a capa não sobe mais por cima do clima.** Com a capa grande, as linhas ao lado dela (Capítulo e Neste livro) entravam depois que o bloco do livro já tinha sido medido. O bloco ficava mais baixo que o texto, e o KOReader o centralizava: a capa subia por cima da linha do clima, e o texto descia até "Sua leitura". Agora o bloco mede tudo o que tem, e cada parte só entra ao lado da capa se couber nela inteira. O teste que reproduz o caso (a foto da tela) entrou na verificação.

## 6.6.2
O que você pediu: o painel não fecha mais com um toque sem querer, um modelo melhor para a nota do Obsidian, o Anotar na tela inteira e o corpo das notas sem precisar abri-las.
- **O painel fecha pelo Fechar**: a última aba embaixo (depois de Notícias) é **Fechar**. Um toque fora das áreas não fecha mais o painel: era esse toque, sem querer ou repetido, que levava de volta à tela do SimpleUI. Quem prefere o jeito antigo liga **Tela e aparência › Painel › Fechar com um toque fora das áreas**. Com as páginas desligadas (sem as abas), o toque fora continua fechando. As abas e o Fechar funcionam mesmo com os toques nas áreas desligados.
- **Modelo da nota**: as anotações ficam embaixo de um título por dia, só com a hora:
  ```
  ## 14/12/2026 · segunda

  - 18:40 · o que você anotou
  - 21:05 · outra anotação
    com uma segunda linha
  ```
  O título do dia entra só na primeira anotação do dia. Nota nova (no **+ Nova nota** ou a que o Anotar cria) começa com as propriedades que o Obsidian mostra (`criada`, `origem: Kindle`, `tags: kindle`) e o título. As anotações antigas, com a data na linha, ficam como estão.
- **Anotar na tela inteira**, como o Editar: em cima, as últimas linhas da nota, para lembrar onde parou; embaixo, o teclado. A hora entra sozinha.
- **O corpo das notas na página Notas**: com uma pasta escolhida, cada nota da lista mostra o texto, sem precisar abri-la: a mais recente com até 6 linhas, as outras com até 2 (sem o título repetido e sem Markdown). O toque abre a nota inteira. Com uma nota só, a página já mostra o fim dela.

## 6.6.1
O que você pediu: os seus plugins no painel, o Fechar das janelas voltando ao painel e o Obsidian como um painel de anotações nos dois sentidos.
- **Página Notas no painel** (entre Tarefas e Notícias): as suas anotações do Obsidian e, embaixo, **Dos seus plugins**, uma linha para cada um (X-Ray: personagens do capítulo; Page Scrubber: grifos para revisar; Para ler depois: notícias salvas). O toque nessa parte abre a janela Dos seus plugins. A linha discreta embaixo da data continua na página Hoje.
- **Obsidian: uma pasta ou uma nota só**: em **Avançado › Cofre do Obsidian › Sincronizar com WebDAV**, navegue até a pasta e toque em **Usar a pasta inteira** ou em **Só a nota: …** (também dá para digitar o caminho, como `/Obsidian/Kindle.md`).
  - **Uma nota só**: a página Notas mostra o fim da nota (as anotações mais recentes). **+ Anotar** acrescenta uma linha com a data ("- 14/12 18:40 · texto") no fim dela. Tocar no texto abre a nota inteira, com **Anotar** e **Editar** (notas de até 48 KB).
  - **Uma pasta**: a página lista as notas mais recentes, com a primeira linha de cada uma; **+ Nova nota** cria uma nota nessa pasta.
  - Com o Wi-Fi ligado, o que você anotou sobe para o Obsidian logo depois, em segundo plano; sem Wi-Fi, sobe na próxima sincronização. O que mudou no Obsidian desce nas atualizações ou no **Sincronizar** da página. Quando a mesma nota muda dos dois lados, as duas versões ficam, como na 6.6.
  - Sem servidor (um cofre copiado para o Kindle de outro jeito), a página funciona do mesmo modo, só no Kindle.
- **Fechar uma janela volta ao painel**: o toque que fecha uma janela às vezes chegava duas vezes ao Kindle (ou a tela demorava e o dedo tocava de novo). O segundo toque caía no painel, fora das áreas, e fechava o painel também, voltando à tela do SimpleUI. Agora o painel ignora toques no primeiro segundo depois de uma janela fechar. O registro passa a anotar como a janela fechou e quanto tempo depois o painel fechou; se ainda acontecer, mande o relatório do Diagnóstico.
- **Uma sincronização do cofre por vez**: anotar duas vezes seguidas não começa duas sincronizações ao mesmo tempo; a segunda roda quando a primeira termina.
- **Atualização mais segura**: a troca de arquivos não regrava os que não mudaram, e os que mudaram vão para o cartão na hora, antes de trocar o nome (se o Kindle reiniciar logo depois, nenhum fica pela metade).
- **Sobre o fechamento ao abrir a 6.6.0**: o registro mostra que o Repouso tinha terminado de carregar nas duas vezes; a queda (Bus error) veio depois, quando o KOReader carregava as fontes. Isso acontece quando o Kindle não consegue ler uma parte de um arquivo do cartão. A mesma 6.6.0 abriu normalmente depois de reiniciar. Se voltar a acontecer, reinicie o Kindle (segure o botão de ligar até reiniciar).

## 6.6.0
O que você pediu: o painel não volta mais à tela inicial do SimpleUI, X-Ray e Page Scrubber funcionando, o cofre do Obsidian sincronizado pelo WebDAV (Koofr), desbloqueio mais rápido e um menu mais curto.
- **Painel e SimpleUI**: abrir um livro, o Estudo do Page Scrubber, o X-Ray ou o Resumo (IA) a partir do painel avisa o SimpleUI que o painel saiu de propósito (a mesma marca que ele usa nas telas dele). Antes a tela inicial do SimpleUI voltava por cima do que o painel tinha acabado de abrir. O registro anota por que o painel fechou ("painel: fechado (abrindo um livro)"); se ainda acontecer, mande o relatório do Diagnóstico.
- **Desbloqueio na hora**: a tela de descanso agora fecha assim que você desbloqueia, como no KOReader. A janela de 8 segundos para tocar num item (6.1) deixava o desbloqueio lento; ela continua opcional em **Seções e widgets › Ao acordar** (5, 8 ou 15 s). Quem tinha escolhido 5 ou 15 s continua com a escolha.
- **X-Ray**: o Repouso agora reconhece também a versão offline do X-Ray (instalada como "offlinexray"); antes só a original, e os personagens não apareciam.
- **Page Scrubber**: o botão **Estudar** entrega o pedido direto ao leitor (antes ele se perdia quando outra janela estava na frente e nada acontecia).
- **Janela Dos seus plugins**: cada plugin instalado tem a sua parte, mesmo sem nada para hoje: **Personagens · X-Ray** (os do capítulo, ou o que falta: abrir o livro, gerar a análise), **Revisar grifos · Page Scrubber** (quantos para hoje, em dia, modo Estudo desligado), **Nota do dia · Obsidian** e **Para ler depois**. Botões **X-Ray**, **Estudar** e **Salvas**. A linha do painel inclui "3 personagens".
- **Cofre do Obsidian pelo WebDAV**: em **Avançado › Cofre do Obsidian › Sincronizar com WebDAV**, escolha um servidor do Armazenamento em nuvem do KOReader (Koofr, Nextcloud...) e a pasta do cofre. O Repouso mantém uma cópia no Kindle igual à do servidor, nos dois sentidos:
  - o que mudou no servidor desce para o Kindle;
  - o que mudou no Kindle sobe para o servidor (com o cofre sincronizado, as notícias salvas vão para "Para ler depois" dentro dele);
  - quando a mesma nota mudou dos dois lados, as duas versões ficam (a do Kindle como "nota (Kindle).md");
  - apagada no servidor e intocada no Kindle, a nota sai do Kindle também; o Kindle nunca apaga nada no servidor.
  Só notas `.md` e a configuração das notas diárias; pastas ocultas, imagens e nomes que o Kindle não aceita ficam de fora. Roda no processo separado, com as atualizações (no automático, no máximo uma vez por hora) ou em **Sincronizar agora**. A senha fica no Armazenamento em nuvem, nunca nas configurações do Repouso.
- **Fora de um livro**: nos modelos Leitura e Almanaque, o espaço dos personagens mostra as **próximas leituras** (título e autor) em vez de ficar vazio.
- **Estação do ano no Almanaque**: no lugar da fase da lua, "Primavera · verão em 7 dias", pelo hemisfério da cidade do clima. Quem desligou a lua fica com a estação desligada.
- **Menu mais curto**: saíram itens repetidos e os que quase ninguém usa:
  - **Usar/Desfazer a combinação sugerida**: escolha os modelos em **Modelo por horário**;
  - os cinco **Tema** repetidos em Aparência: o horário escuro foi para o **Tema** da frente;
  - **Ver tarefas** e **Ver previsão do tempo** repetidos dentro de Tarefas e Clima: ficam em **Ver agora**;
  - **Notícias salvas** em Ver agora: abre pelo botão **Salvas** das Notícias e de Dos seus plugins;
  - em Testes e diagnóstico, **Pausar os preparos**, **Pausar sozinho depois de uma queda** e **Baixar em um processo separado**: os padrões continuam valendo, e o preparo ainda pausa sozinho depois de uma queda.
  O **Cofre do Obsidian** saiu de Ver agora e foi para Avançado.

## 6.5.0
As integrações sugeridas na 6.4 e os ícones das ações rápidas no estilo do SimpleUI.
- **Ícones das ações rápidas no traço do SimpleUI**: no SimpleUI 3.x, as ações do Repouso (Repouso, Agenda, Clima, Notícias, Tarefas, Nova tarefa, Leitura e Livro atual) usam os mesmos símbolos finos dos atalhos do próprio SimpleUI, do mesmo tamanho e peso. O Repouso é o leitor (tablet). Nas versões antigas do SimpleUI continuam os ícones em SVG.
- **Dos seus plugins** (painel): uma linha discreta embaixo da data, só quando há algo: "Revisar 4 grifos · Nota do dia: 3 tarefas · 3 salvas para ler" (onde não cabe, "4 grifos · 3 tarefas · 3 salvas"). O toque abre a janela com cada parte. Liga e desliga em **O que aparece no painel**; também em **Ver agora › Dos seus plugins**.
  - **Page Scrubber**: com o modo Estudo dele ligado, quantos grifos do livro em leitura estão para revisar hoje (os nunca estudados e os vencidos). O botão **Estudar** abre o livro e o Estudo do Page Scrubber.
  - **Obsidian**: escolha a pasta do cofre sincronizado com o Kindle em **Ver agora › Cofre do Obsidian**. O Repouso lê a nota de hoje (a pasta e o formato do nome vêm das Notas diárias do Obsidian) e mostra as tarefas "- [ ]" abertas, sem as datas e marcas do plugin Tasks. Nunca altera o cofre.
  - **Para ler depois**: quantas notícias salvas; o botão **Salvas** abre a lista.
  - Tudo só leitura e só no painel: o bloqueio não lê nada disso. O resultado fica guardado por 5 minutos, para o relógio do painel não reler arquivos a cada minuto.
- **Avisos que somem sozinhos**: "Salva em salvas", "12 marcadas como lidas", "Feita" e outras confirmações curtas aparecem no alto da tela e somem, sem pedir toque, como os avisos do KOReader. Erros e textos longos continuam na janela de sempre.
- **Notas salvas mais seguras no Obsidian**: um parágrafo da notícia que começasse com "#", ">", "-" ou "1." virava título, citação ou lista no Obsidian; "[[...]]" virava um link para uma nota inexistente e "%%...%%" escondia o texto. Agora esses trechos ficam como texto, e ao reler no Kindle aparecem iguais.

## 6.4.0
O que você pediu: unidade visual nas telas e janelas, notícias melhores e um ícone novo.
- **A mesma barra em cima de todos os modelos** da tela de descanso (Completa, Leitura, Capa, Mínima, Grifo do dia e Almanaque): o lembrete ou a hora à esquerda, a bateria à direita e, discreto, **o nome do modelo** ("Leitura", "Almanaque"...) no lugar de "Em repouso". A bateria fica sempre ali (saiu do corpo da Mínima e da Capa), e abaixo de 20% a barra fica preta em qualquer modelo.
- **"Bloqueado às" igual em todos**: o mesmo tamanho e a mesma regra em todos os modelos. A Mínima agora respeita a escolha "Hora do bloqueio" (antes ignorava o "Só a data" e o relógio grande).
- **Página Notícias como primeira página de jornal**: no alto, "3 novas · atualizado 21:10"; a primeira notícia não lida em destaque, com a linha fina; as outras separadas por dia (HOJE, ONTEM, 10/12), com ✓ nas já lidas.
- **Janela das Notícias**: o subtítulo diz quantas são novas, e o botão **Lidas ✓** marca todas como lidas de uma vez. As marcas de lida não se perdem mais (antes só as 50 últimas eram lembradas, e as mais antigas voltavam como novas).
- **Notícia com a rede fraca**: abrir uma notícia não espera mais a página baixar quando a conexão está ruim (antes a tela podia travar até 20 segundos); mostra o resumo, e o botão **Completo** tenta de novo, com um limite de 12 segundos.
- **Janelas mais limpas**: as janelas de uma página só não mostram mais a linha apagada "‹ 1 / 1 ›" (o tamanho da janela não muda); o "atualizado" do Clima, das Tarefas e das Notícias usa o mesmo formato ("atualizado 21:10" hoje, "atualizado 10/12 21:10" antes).
- **Ícone novo nas ações rápidas do SimpleUI**: o leitor com o relógio, mais limpo e legível em tamanho pequeno, no mesmo traço dos outros ícones.
- **Estabilidade**: o teste de telas aleatórias cobre os seis modelos, os tamanhos de letra maiores e a tela de 758×1024; corrigida uma medida que reservava sempre duas linhas para cada manchete.
- **Para quem usava**: a capa do modelo Capa ficou um pouco menor (cerca de 7%) para dar lugar à barra; o modelo Leitura não repete mais a meta na barra.

## 6.3.0
Cada coisa ligada num lugar só, o Almanaque mais completo e a Capa maior.
- **Um lugar só para ligar e desligar**: as listas **Seções e widgets › O que aparece no painel** e **O que aparece na tela de descanso** valem para todos os modelos. Saíram os interruptores repetidos: "Mostrar clima", "Faixa da semana sob a data", "Mostrar no resumo de hoje", os de agenda, livros, grifo, estatísticas, cartões de leitura e personagens em Seções e widgets, "Clima numa linha", "Capa em tela cheia", **Tela calma**, **À noite, só livro e leitura** e as linhas de clima, agenda e grifo do Almanaque. Marcar um item numa lista liga o que for preciso; desmarcar nas duas telas desliga de vez (nada é baixado ou preparado para ele).
- **Suas escolhas continuam**: a Tela calma vira Estatísticas, Metas e Tarefas desmarcadas na lista da tela de descanso; "À noite, só livro e leitura" vira o **modelo por horário** com a Leitura na noite e na madrugada, com o compromisso de amanhã; quem usa o modelo Leitura continua vendo os personagens.
- **Personagens do capítulo (X-Ray)** e **Cartões de leitura** entraram nas listas (o primeiro só na tela de descanso, o segundo só no painel). Os personagens agora aparecem **também no Almanaque** e nos outros modelos, e vêm ligados de início.
- **Grifo do dia**: a fonte, o tamanho, o livro e autor e a troca a cada bloqueio num submenu só (**Seções e widgets › Grifo do dia**).
- **Opções dos modelos** ficou só com o que é jeito de mostrar: agenda em destaque, o compromisso de amanhã à noite e as linhas do Almanaque (sol, lua e feriado).
- **Almanaque**: uma **capa pequena do livro em leitura** à direita da data, com a barra de progresso (toque para abrir o livro); a linha **PREVISÃO** com os 3 dias seguintes; os **personagens do capítulo**; e o espaço que sobrava embaixo agora é distribuído entre os blocos. O que não cabe (com letra grande, por exemplo) fica de fora, na ordem: grifo, personagens, agenda.
- **Capa**: a capa ficou ainda maior (de ~320×480 para ~415×620 na tela de 600×800). Sem a barra de cima: embaixo, a barra de progresso da largura da capa, o título e o autor, e uma linha com a porcentagem, o tempo para terminar e a hora do bloqueio (a bateria só quando está abaixo de 20%).
- **Clima nos modelos simples**: com o Clima marcado na lista da tela de descanso, a linha discreta do clima aparece na Leitura, Capa, Mínima e Grifo do dia (antes era uma opção à parte).

## 6.2.0
Telas de descanso com menos produtividade e mais informação, cada uma com o seu interruptor.
- **Modelo Almanaque** (Tela de descanso › Modelo): o dia da semana grande e a data com o ano; embaixo, uma ficha com o **clima**, o **nascer e o pôr do sol** (com as horas de sol), a **fase da lua** ("Lua crescente · cheia em 12 dias"), o **próximo feriado** ("Natal · daqui a 14 dias"), a **agenda** e um **grifo**. Sem metas nem números de leitura. Cada linha liga e desliga em **Opções dos modelos › Almanaque: o que mostrar**. A lua e os feriados são calculados no próprio Kindle; o sol vem da previsão do tempo.
- **Opções dos modelos** (Tela de descanso › Opções dos modelos), todas desligadas de início:
  - **Clima numa linha**: uma linha discreta com o ícone, a temperatura e a máxima e a mínima nos modelos Leitura, Capa, Mínima e Grifo (uma opção só para os quatro).
  - **Agenda em destaque**: os 2 próximos compromissos em letra grande, para ler de longe, na Mínima e no Almanaque (sem nada hoje, os de amanhã).
  - **Capa em tela cheia** (modelo Capa): a capa ocupa a tela; embaixo, uma linha só com a hora, a porcentagem e o clima.
  - **Trocar o grifo a cada bloqueio**: em vez de um grifo por dia, um trecho diferente a cada bloqueio, em todos os lugares onde o grifo aparece. A lista é preparada com o Kindle acordado; o bloqueio continua sem abrir livros.
- **Capas maiores na tela de descanso completa**: as capas de "Lendo agora" e "Próximas leituras" ficaram cerca de um terço maiores (a agenda cede uma linha quando está cheia). O painel não muda.

## 6.1.1
Textos que ficavam em português com o plugin em inglês ou espanhol.
- "Ainda não há tarefas", "Defina a cidade", os títulos "Lendo agora" e "Próxima leitura", "Projeto" e o aviso de troca de tema agora seguem o idioma escolhido. A conferência automática do GitHub pegou o primeiro deles (ela falhava desde a 6.0.2); um teste novo impede a volta.

## 6.1.0
Toque na tela de descanso que funciona, tela calma e mais integração com os plugins que você usa.
- **Toque na tela de descanso**: no Kindle, a tela de descanso fechava no instante em que você apertava o botão de ligar (é o padrão do KOReader), e o toque num livro, na agenda ou no clima nunca chegava. Agora ela fica **8 segundos** depois de acordar: toque num item para abri-lo, em outro lugar para voltar, ou espere. Ajuste em **Seções e widgets › Ao acordar**, logo abaixo de Toques na tela (5 s, 8 s, 15 s ou fechar na hora). Nada muda nas configurações do KOReader.
- **Tela calma** (opcional): **Tela de descanso › Tela calma (sem metas nem números de leitura)** tira meta, sequência, minutos lidos, barras da semana, metas, tarefas, dias de bateria e o "~64 dias no seu ritmo", e deixa hora, data, clima, agenda, o livro, o grifo e os personagens. O painel continua igual.
- **Modelo Leitura**: sem estatísticas, os personagens e o trecho do dia sumiam. Corrigido.
- **Livro em leitura**: os detalhes (toque longo) mostram os **personagens do capítulo**. Com o **AI Assistant** instalado e o livro aberto, o botão **Resumo (IA)** pede ao Assistant o resumo do que você já leu.
- **SimpleUI**: duas ações rápidas novas, **Leitura** (a leitura da semana) e **Livro atual**. Também existem como gestos.
- **Diagnóstico**: mostra se o AI Assistant está ativo e o tempo para tocar ao acordar.
- **Código mais enxuto**: nenhum arquivo passa de 1.000 linhas; o `main.lua` e o `repouso_view.lua` foram divididos em partes menores, sem mudar nada na tela (conferido tela a tela).

## 6.0.3
O tempo para terminar o livro explicado, o painel que não bloqueia e o bloco do clima mais legível.
- **"~12 h · 64 dias" explicado**: agora aparece "faltam ~12 h · ~64 dias no seu ritmo" (onde não cabe, uma forma mais curta). As ~12 h são o tempo de leitura que falta no livro (a sua média por página nele vezes as páginas que faltam); os ~64 dias são esse tempo dividido pela sua média de leitura por dia nas últimas 2 semanas, somando todos os livros. O toque longo no livro em leitura, no painel, mostra a conta por extenso em **Para terminar**.
- **Painel aberto sem bloquear**: novo item no menu principal, **Painel aberto: bloqueia como o KOReader / não bloqueia na tomada / nunca bloqueia**. No Kindle, o ajuste antigo ("Manter sempre acordado") não segurava o relógio de bloqueio do próprio Kindle, e o painel bloqueava depois de 15 minutos mesmo assim. Agora o painel avisa o KOReader a cada minuto, como um toque, enquanto estiver na frente. Livros, menus e biblioteca continuam bloqueando normalmente. "Nunca bloqueia" gasta bateria; com a economia de bateria ligada, só vale na tomada.
- **Bloco do clima mais legível**: nos próximos dias, a máxima em negrito e a mínima mais clara (sem a barra), a chance de chuva com uma gota ("65%" no lugar de "chuva 65%", que ficava apertado) e os dias com a primeira letra maiúscula. O filete sobre os próximos dias tinha a cor do fundo e não aparecia; agora aparece. No gráfico das próximas 12 horas, a temperatura vem em negrito sobre cada hora marcada (a cada 3 h), e as barras de chuva ficaram mais altas e escuras.

## 6.0.2
Contagem igual à do SimpleUI, Caixa de entrada do Mindwtr e nova tarefa em um toque.
- **Tempo e páginas como no SimpleUI**: o tempo que falta para terminar o livro usa a mesma conta do SimpleUI (média por página com o limite de tempo por página do plugin Estatísticas, vezes as páginas, vezes a parte que falta, pela porcentagem do rodapé). Páginas de hoje e dias da sequência só contam com tempo de leitura; a maior sequência olha todo o histórico. Num banco de teste, os números do Repouso e do SimpleUI saíram iguais.
- **Dias congelados do SimpleUI**: contam na sequência do Repouso e aparecem como ponto vazado no cartão e na janela Sequência (só leitura; nada muda no SimpleUI).
- **Página lógica**: com páginas de referência ligadas no livro, "p. 153 de 320" usa o número do livro impresso, como o SimpleUI. Porcentagem e tempo continuam pelas páginas da tela.
- **Mais coisas ao lado da capa** (modelo Leitura): o capítulo atual e quantas páginas faltam nele, e quanto você já leu do livro ("5 h 20 lidos · em 9 dias"), só quando cabem.
- **"1" ao lado de PERSONAGENS**: era o título do capítulo no sumário do livro (só o número). Agora aparece "cap. 1" (também "12." e numerais romanos como "IV").
- **Frases dos personagens sem "…"**: cada descrição é encurtada até uma parte que caiba inteira (antes de uma vírgula ou travessão, ou palavra por palavra), sem terminar em "de" ou "e".
- **Tarefas do Mindwtr**: a janela Tarefas e o painel mostram a **Caixa de entrada** (as tarefas novas, a mais nova primeiro) e, na janela, também Próximos prazos, Aguardando e Algum dia. Antes as tarefas novas só apareciam depois de processadas no Mindwtr.
- **Nova tarefa em um toque**: ação rápida **Nova tarefa** no SimpleUI, gesto "Repouso: nova tarefa no Mindwtr" e linha **+ Nova tarefa** na página Tarefas do painel abrem direto o teclado. Sem Wi-Fi, a tarefa vai para a fila sem perguntar e já aparece na Caixa de entrada.
- **Toque em "Bateria x%"** abre a janela da bateria (antes abria a Leitura da semana). O toque nas estatísticas, ao lado, continua abrindo a Leitura da semana.

## 6.0.1
Estatísticas em barras, painel só com agenda e tarefas na página Semana.
- **Leitura da semana em barras novas**: a janela (toque nas estatísticas ou Ver agora › Leitura da semana) mostra o total, a média por dia e em quantos dias a meta foi cumprida em números grandes, e os 7 dias nas mesmas barras verticais do modelo Leitura: os minutos em cima, a meta tracejada e hoje em negrito. As barras deitadas antigas saíram.
- **Leitura de hoje**: cada livro do dia ganhou uma barra com o tempo lido (a maior é a do livro mais lido).
- **Cartão Média diária**: os 7 dias em barrinhas, no lugar da legenda "últimos 7 dias".
- **Página Semana do painel só com a agenda**: a leitura da semana saiu dela e fica na tela de descanso (modelo Leitura). O ajuste "Semana de leitura em barras" saiu do menu.
- **Mesmo desenho em todas as barras**: as barras das janelas (meta do dia, projetos, livro, bateria) agora são arredondadas, com trilho cinza, como as do painel e da tela de descanso. A legenda da meta não diz mais "em preto", que ficava errado no tema escuro.
- **Páginas do painel alinhadas**: nas páginas Semana, Tarefas e Notícias, a faixa do lembrete e as abas ficavam 5 px fora do lugar em relação à página Hoje.

## 6.0.0
O bloqueio só mostra o que já está pronto: nada de disco, banco de dados ou rede na hora de bloquear.
- **Retrato do bloqueio**: com o aparelho acordado e parado (alguns segundos depois de acordar, de fechar um livro ou de uma atualização), o Repouso prepara tudo o que a tela de descanso vai mostrar: agenda, feriados, tarefas, clima, estatísticas, livro atual, sugestões com capa, grifo do dia e personagens do X-Ray. Ao bloquear, ele só usa a memória:
  - o banco de estatísticas não é aberto, nem sem livro aberto (antes era aberto nesse caso);
  - o livro atual não lê o histórico, as configurações do livro nem o banco de capas;
  - capas, agenda e tarefas não são lidas do disco;
  - só fica a pequena marca de etapa que liga o modo seguro se o aparelho travar no meio.
  Se algo ainda não estiver pronto (o primeiro bloqueio depois de abrir o KOReader), é lido na hora, como antes, e o Diagnóstico mostra o quê ("Retrato do bloqueio: … lido na hora: clima").
- **Dados novos aparecem no bloqueio seguinte**: um calendário, a previsão ou as tarefas baixados depois do retrato fazem o bloqueio ler de novo só aquele arquivo, e o retrato é refeito logo depois da atualização.
- **Notícias e envio das tarefas também no processo separado**:
  - "Atualizar notícias" e a atualização automática baixam os feeds fora do KOReader. O texto completo das manchetes continua sendo baixado aos poucos;
  - as mudanças do Mindwtr esperando o Wi-Fi ("Feita", "Amanhã", "+ Nova") são enviadas no processo separado. Uma mudança feita durante o envio continua na fila;
  - cada etapa tem o seu limite de tempo. Na 5.9 as tarefas do Mindwtr podiam ser encerradas antes de terminar um download grande.
- **Configurações convertidas uma vez**: o arquivo de configurações guarda a versão dele, e as conversões de versões antigas rodam uma só vez, não a cada abertura. Instalação nova segue o idioma do KOReader; quem já usava continua como estava.
- **Menu mais enxuto**:
  - "Ver a tela de descanso agora" fica em Atualização e ajuda, no lugar da pré-visualização antiga, e mostra a tela como no bloqueio de verdade;
  - "Testar a velocidade do bloqueio" e "Medir o desempenho" viraram "Medir a velocidade do bloqueio" (o tempo de cada etapa e as 10 montagens), em Testes e diagnóstico.

## 5.9.0
Primeiro passo rumo à 6.0: o KOReader não espera mais pela rede, e o Repouso convive melhor com os outros plugins.
- **Downloads num processo separado**: calendários, clima e tarefas do Mindwtr são baixados num processo à parte, do mesmo jeito que o KOReader faz em outras buscas. Enquanto a rede demora, a tela continua respondendo, e um bloqueio no meio de uma atualização não espera o download acabar. O processo separado só grava os arquivos baixados; quem aplica o resultado é o KOReader.
  - cada etapa tem limite de tempo; passou dele, o processo é encerrado e a rede fica marcada como fraca, como antes;
  - "Cancelar" na mensagem de atualização encerra o download na hora, sem esperar a etapa acabar;
  - desligar ou reiniciar o aparelho encerra o que estiver baixando;
  - com mudanças do Mindwtr esperando na fila, as tarefas continuam sendo enviadas e baixadas no próprio KOReader, para a fila não se perder;
  - as notícias continuam como antes (já são baixadas aos poucos).
- **Novo ajuste** em Atualização e ajuda › Testes e diagnóstico: "Baixar em um processo separado" (ligado). Desligado, ou num KOReader sem esse recurso, tudo roda como na 5.8.
- **Diagnóstico**: mostra se os downloads estão no processo separado e como foi o último (etapa, resultado e duração). O resumo avisa quando outro plugin também intercepta a tela de descanso.
- **Convivência com outros plugins**:
  - o Repouso se registra com um nome próprio (`repouso_main`) em vez do nome genérico `main`, que todo plugin do KOReader usa;
  - eventos que todos os plugins recebem (abrir livro, virar página, bloquear, acordar, rede conectada) nunca param no Repouso: seguem para os outros plugins mesmo se algo falhar aqui;
  - testes novos simulam outro plugin por cima da tela de descanso e o SimpleUI, e conferem que o Repouso não cria variáveis globais nem muda o caminho de módulos do KOReader.

## 5.8.0
Versão de estabilidade: correção do travamento ao bloquear, a capa do livro aberto de volta à tela de descanso e código mais enxuto.
- **Kindle parado na tela de bloqueio**: no modo sem framework, ao acordar o Repouso perguntava ao Kindle a lista de serviços (`lipc-probe`) e o KOReader esperava a resposta. Se ela não viesse, o KOReader ficava parado na tela de bloqueio até um reinício manual. Agora essa consulta roda em segundo plano, é encerrada em 4 segundos e o KOReader nunca espera por ela. Uma resposta cortada não é usada.
- **Sem briga com outros plugins pela tela de descanso**: quando outro plugin também intercepta a tela de descanso, o Repouso se põe por cima dele no máximo 3 vezes por sessão; depois deixa o outro por cima. Antes, dois plugins que queriam ficar por cima se envolviam a cada bloqueio, e a cadeia de chamadas crescia sem fim. O Diagnóstico avisa quando isso acontece.
- **A capa do livro aberto aparece no bloqueio**. Antes ela só aparecia se o preparo da leitura tivesse rodado e se o painel não a tivesse descartado. Na prática a tela Leitura saía sem capa: o preparo era adiado com pouca memória ou com o X-Ray ocupado, e o painel com os livros escondidos descartava a capa. Agora:
  - a capa do livro aberto é preparada uma vez por livro, alguns segundos depois de abri-lo, num tamanho pequeno que serve a todas as telas;
  - ela fica guardada à parte: limpezas de memória e o painel não a descartam;
  - se o cache de capas do KOReader não tiver a capa, ela vem do próprio livro, como na tela de descanso do KOReader;
  - com pouca memória no bloqueio, as capas já preparadas continuam aparecendo (nada novo é decodificado).
- **Capa maior com os personagens cabendo**: no modelo Leitura, a capa ocupa até 36% da altura. Quando falta espaço, primeiro os espaços entre os blocos diminuem e as barras da semana ficam um pouco mais baixas; os 3 personagens cabem também com letra grande.
- **Painel com as tarefas em destaque sem a barra "Semana"**.
- **Código mais enxuto**: saíram funções que nada usava (uma delas mexia no caminho de módulos do KOReader, o que podia atrapalhar outros plugins) e trechos repetidos do modelo Leitura. Um teste novo impede que o plugin volte a esperar por comandos do sistema.
- **Correção**: eventos que passam da meia-noite mostravam "até" em português nas janelas em inglês e espanhol; agora aparece "11/12 22:00 – 12/12 01:00".

## 5.7.1
- **Personagens acompanham o capítulo**: ao entrar num capítulo novo, a lista de personagens do X-Ray é refeita (5 segundos depois, com o leitor parado), em vez de esperar os 10 minutos do preparo da leitura. Virar páginas no mesmo capítulo não refaz nada, e com o X-Ray ocupado a lista espera a próxima página.
- **Modelos novos conforme a hora**: o Leitura pode ser escolhido para cada parte do dia, e a combinação sugerida (Tela e aparência › Tela de descanso › Modelo) ficou assim: madrugada Mínima, manhã Completa, tarde e noite Leitura. O item Modelo mostra qual modelo vale agora. Quem já usava a combinação antiga continua com ela até tocar no item de novo.
- **Tela Leitura presa no alto**: com pouco conteúdo, a tela não desce mais; a sobra fica embaixo.
- **Sem personagens, a seção some**: se o X-Ray não estiver instalado, ainda não tiver analisado o livro ou não houver ninguém até ali, a tela de descanso não mostra a seção nem o aviso; o espaço fica para o resto. O motivo continua no Diagnóstico.

## 5.7.0
- **Novo modelo da tela de descanso: Leitura** (Tela e aparência › Tela de descanso › Modelo). A tela fica toda para a leitura, em letra maior:
  - o livro em leitura, com capa, título, autor, porcentagem, página, barra de progresso e o tempo que falta;
  - "Sua leitura": hoje, média por dia e dias seguidos em números grandes, e os últimos 7 dias em barras. Com meta diária, uma linha tracejada marca a meta, e os dias que a cumpriram ficam em preto;
  - os personagens do capítulo (X-Ray), com espaço reservado e o capítulo atual ao lado do título da seção.
- **Quando os personagens não aparecem, o Diagnóstico diz por quê**: X-Ray não instalado ou antigo, livro ainda não analisado, nenhum personagem até ali, ou o preparo ainda não rodou (ele roda ao abrir o livro e a cada 10 minutos de leitura). Na 5.7.0 o motivo também aparecia na tela; desde a 5.7.1 a seção some.
- **Painel com as tarefas em destaque** (Agenda e tarefas › Calendário): na página Hoje, as tarefas do Mindwtr vêm logo abaixo do relógio e do clima, em letra maior, e a agenda vem depois, também maior. Os livros saem do painel e ficam para a tela de descanso.
- **Barras de leitura redesenhadas**: as barras da página Semana são as mesmas do modelo Leitura (meta tracejada, hoje em negrito). Os minutos de cada dia são lidos uma vez por dia, com o aparelho acordado; o bloqueio não abre o banco de estatísticas.
- **Correção**: um arquivo de tarefas do Mindwtr com algo inesperado podia impedir o painel de abrir. Agora só a linha de tarefas some.

## 5.6.0
- **Erro de cor na tela de descanso** ("blitbuffer.lua:601: attempt to index local 'color'"): com um livro aberto, a tela completa às vezes falhava e entrava a versão simples. A causa era uma comparação de cor com "nada": no KOReader, comparar uma cor assim quebra a tela inteira. Corrigido nos dois lugares em que acontecia. Os testes agora usam cores iguais às do KOReader, para esse tipo de erro não voltar.
- **O Repouso espera os outros plugins**: o preparo da tela de descanso fica para depois quando a memória livre está baixa ou quando o X-Ray está trabalhando (pré-gerando o livro, escaneando nomes ou unidades, buscando em segundo plano). Ele tenta de novo a cada 2 minutos, até 5 vezes. O Diagnóstico mostra quantas vezes esperou e por quê.
- **Último travamento no Diagnóstico**: o Repouso lê o fim do crash.log (só quando você abre o Diagnóstico, sem enviar nada) e mostra:
  - quando foi a última queda e de que tipo ("Segmentation fault", erro do Lua ou arquivo do KOReader com defeito);
  - as últimas linhas antes da queda e de qual plugin elas são (X-Ray, Storefront, Tomedown…);
  - se o Repouso estava fazendo algo naquela hora.
  Caminhos de arquivos e títulos de livros não aparecem.
- **Pausa automática depois de uma queda**: se o KOReader fechar no meio de um preparo do Repouso, a próxima abertura fica sem preparos em segundo plano até reiniciar o KOReader. A tela de descanso funciona igual, montada na hora do bloqueio. Dá para desligar ou pausar à mão em Atualização e ajuda › Testes e diagnóstico.
- **Personagens do capítulo (X-Ray)** (Tela e aparência › Seções e widgets, desligado de início): com um livro aberto, a tela de descanso mostra até 3 personagens do capítulo atual, com uma linha de descrição. A lista vem do plugin X-Ray, só com o que ele já mostraria naquele ponto do livro (sem spoilers), e é preparada enquanto você lê. Aparece só se sobrar espaço.

## 5.5.1
- **Botões cortados na borda de baixo da tela**: na janela da notícia, a última linha de botões (A−, A+, Salvar) saía cortada. O espaço dos botões era estimado com a altura de um item de menu, que é menor que a de um botão; com três linhas embaixo (páginas, navegação e letra), a diferença empurrava a última para fora da tela. Agora a altura dos botões é medida no próprio KOReader, em todas as janelas. Se algum conteúdo ainda passar do tamanho da tela, os botões ficam presos à borda de baixo, inteiros.

## 5.5.0
- **Reserva quando a tela do Repouso falha**: se até a tela de emergência falhar e a proteção do KOReader estiver em "manter a tela como está", aparece a mensagem de bloqueio do KOReader. Antes ficava a página do livro, e parecia que o Kindle nem tinha bloqueado. O seu ajuste não muda, e o Diagnóstico avisa quando isso aconteceu.
- **Ver a tela de descanso agora** (Testes e diagnóstico): mostra a tela de descanso como ela sairia ao bloquear, sem bloquear o aparelho. Com um livro aberto, ela é montada do jeito leve do bloqueio. Toque para fechar.
- **Registro de atividade**: o crash.log do KOReader só diz "Segmentation fault", sem dizer qual plugin falhou. Agora o Repouso anota no crash.log quando começa e termina cada bloqueio e cada preparo. Se o KOReader fechar no meio de um preparo, a próxima abertura registra isso, e o Diagnóstico mostra "o KOReader fechou durante: …".
- **Trecho do dia ajustável** (Tela e aparência › Seções e widgets): até 2, 3 ou 4 linhas, e com ou sem "— Título, Autor" embaixo.
- **Local dos eventos sem cortes**: quando o endereço não cabe, saem as últimas partes ("Rua X, 10, Bairro" → "Rua X, 10" → "Rua X"). Se nem a primeira couber, fica só o título.

## 5.4.3
- **Abrir o KOReader sem o framework podia fechá-lo**. Logo depois de abrir, o Repouso conferia o serviço do Kindle que avisa o KOReader do bloqueio e, se não o achasse, criava outro com o mesmo nome do que o KOReader tinha acabado de criar. Agora a conferência só acontece ao acordar, como deveria. Além disso, o serviço só é recriado quando a lista de serviços do Kindle foi lida por inteiro.
- **Trecho do dia mais bem acabado**:
  - Sem o espaço em branco entre o trecho e o livro: a caixa do texto ficava sempre com a altura de 4 linhas, mesmo com um trecho de 2.
  - O livro aparece à direita, como a assinatura de uma citação: "— Título, Autor". Um título longo perde o subtítulo, e com vários autores aparece só o primeiro.
  - Grifos que já vinham entre aspas não ficam com aspas dobradas, e quebras de linha e espaços repetidos do grifo somem.
  - O mesmo vale para o modelo "grifo do dia" da tela de descanso.
- **Linhas cortadas na tela de descanso**:
  - A lista da tarefa em foco virava "Título… 11/21 (+1 lista):…", sem nenhum item. Quando a linha inteira não cabe, aparece a forma curta: "Lista 11/21: item · item".
  - No clima, "chuva até 63%" virava "chuva até…". Agora aparece inteiro, ou "chuva 63%", ou nada, conforme o espaço.
  - A lista da tarefa em foco também aparece traduzida em inglês e espanhol.

## 5.4.2
Bloqueio com um livro aberto.
- **Bloquear lendo ficou leve**. Com um livro aberto, a tela de descanso não consulta mais o banco de estatísticas de leitura e não decodifica capas na hora de bloquear. O KOReader e outros plugins gravam nesse banco justamente ao bloquear, e a disputa podia atrasar ou travar o bloqueio. Agora:
  - **As estatísticas e a capa do livro são preparadas enquanto você lê**: ao abrir o livro e, no máximo, a cada 10 minutos de leitura, sempre num momento em que o leitor está parado.
  - **O "faltam ~" é refeito para a página atual** com o total do livro já calculado, sem consultar o banco.
  - **Uma capa que não foi preparada fica de fora daquele bloqueio**: aparece o cartão com título e autor. O painel continua igual.
  - Sem livro aberto, o bloqueio funciona como antes.
- **Diagnóstico avisa sobre o Customisable Sleep Screen**. Esse plugin, por padrão, exporta os dados do livro a cada bloqueio e grava no banco de leitura ao mesmo tempo que o Repouso monta a tela. Se o bloqueio com livro aberto ainda travar, desligue a exportação ao bloquear nesse plugin. O Diagnóstico também avisa se ele estiver escolhido como tela de descanso do KOReader.

## 5.4.1
Correção urgente da atualização.
- **Atualizar pelo plugin podia fechar o KOReader e deixá-lo sem abrir**. A atualização baixa dezenas de arquivos seguidos; no Kindle, isso podia esgotar a memória e fechar o KOReader no meio da troca dos arquivos. A pasta do plugin ficava com arquivos de duas versões, e a atualização automática ao abrir dava erro e fechava o KOReader de novo. Agora:
  - **Uma troca interrompida termina sozinha** na próxima abertura, mas só quando todos os arquivos novos já tinham sido baixados e conferidos. Uma queda durante o download não mexe nos arquivos instalados.
  - **Cada arquivo é gravado inteiro ou não é gravado**: nunca fica um arquivo cortado pela metade.
  - **A memória é liberada durante o download**, a cada arquivo.
  - **Os arquivos novos funcionam com os antigos**, enquanto a troca não termina.
- Se o KOReader já não estiver abrindo por causa da atualização para a 5.4.0: ligue o Kindle no computador, apague a pasta `koreader/plugins/repouso.koplugin` e copie a desta versão no lugar. As configurações, os calendários e as notícias salvas ficam fora dessa pasta e não se perdem.

## 5.4.0
Versão de polimento: código reorganizado, correções e o plugin inteiro traduzido.
- **Bloquear com um livro aberto e pouca memória**: quando sobra pouca memória livre (menos que o dobro do limite de "pouca memória"), aquele bloqueio sai sem capas, que é o passo que mais pesa. O painel continua com capas e, sem livro aberto, o bloqueio volta ao normal. O **Diagnóstico** avisa quando isso aconteceu.
- **Economia de bateria ligada: rede extra só na tomada**. Procurar nova versão e baixar o texto completo das notícias esperam o Kindle estar carregando. Calendários, clima e tarefas continuam como antes.
- **Tarefas avisam quando a fila não foi enviada**: se o Mindwtr recusar o que ficou esperando o Wi-Fi, a janela Tarefas diz "N não enviada(s)" (em vez de "esperando o Wi-Fi") e mostra o erro. Ações descartadas, porque a tarefa mudou ou sumiu no Mindwtr, também aparecem.
- **Menu e janelas em inglês e espanhol por inteiro**: antes, os itens que mostram um valor ("Dias de previsão: 3", "Calor a partir de 35°"), os submenus montados na hora (feriados) e algumas mensagens das janelas ficavam em português.
- **Configurações estragadas não quebram mais nada**: um valor do tipo errado no arquivo de configurações (editado à mão, importado ou de uma versão antiga) vale como o padrão. Antes, isso podia quebrar a agenda, a tela de descanso e partes do menu.
- **Correções**:
  - **Guardar notícias por** era ignorado: as notícias eram guardadas pelo prazo padrão.
  - Coleções com nome em maiúsculas acentuadas ("PRÓXIMAS LEITURAS") não eram reconhecidas como lista "Quero ler".
  - Importar configurações agora também recalcula o grifo do dia e as notícias.
  - O aviso "Sem internet" não aparece mais por cima da tela de descanso, e o reinício automático depois de atualizar não acontece com o Kindle bloqueado (a janela fica esperando a sua escolha).
  - O pré-cálculo para o bloqueio não roda com o Kindle bloqueado nem depois de o leitor fechar.
  - A janela de um projeto sem contagem de tarefas não dá mais erro.
- **Código dividido em partes menores**: `main.lua`, o desenho das telas, as janelas, o menu e o Mindwtr foram separados em arquivos por assunto (o maior caiu de 2.700 para 1.300 linhas). O comportamento não muda; a atualização pelo plugin instala os arquivos novos sozinha.
- Testes novos percorrem cada item do menu e cada janela (vazio, configurado, tema escuro, inglês, configurações e caches estragados).

## 5.3.1
Correções de travamentos e de lentidão.
- **Bloquear com um livro aberto**: a tela de descanso agora só usa o que já está pronto. Antes, em alguns casos (lista de sugestões ou grifo do dia ainda não calculados, primeiro bloqueio do dia), ela varria a pasta de livros ou abria os arquivos de até 25 livros na hora de bloquear. Com um livro aberto, e pouca memória livre, isso atrasava o bloqueio ou travava o Kindle. Agora, sem lista pronta, aparece a última calculada (ou nenhuma), e o cálculo é feito ao acordar.
- **Conexão fraca ou sem Wi-Fi não trava mais**:
  - Depois de uma falha de rede (tempo esgotado, sem rota), o que é automático (atualização, notícias, textos completos, verificação de versão, fila do Mindwtr) espera alguns minutos em vez de tentar de novo a cada vez que o Kindle acorda.
  - Os tempos de espera ficaram mais curtos: até 15 s por pedido no automático e 20 s quando você pede.
  - Numa falha de rede, o clima não tenta a segunda fonte e as notícias não tentam os outros feeds: a atualização para e diz o motivo.
- **Atualizar em etapas**: a mensagem mostra o que está sendo baixado ("Atualizando clima… (2 de 4)"), e um toque nela cancela o resto.
- **Mindwtr mais rápido**:
  - **Atualizar** na janela Tarefas baixa só as tarefas (antes baixava também todos os calendários e todas as notícias). O da Agenda baixa calendários e tarefas, sem notícias.
  - As mudanças que esperavam o Wi-Fi vão todas numa gravação só (antes, uma por vez, cada uma baixando e enviando o arquivo inteiro). Depois do envio, a lista não é baixada de novo.
  - O envio do arquivo tem mais tempo (60 s), para não falhar em Wi-Fi lento.
- **Janelas de confirmação respondem na hora**: depois de tocar em Feita, Amanhã, Atualizar ou Voltar, a confirmação fecha antes do trabalho começar (antes ela ficava parada na tela, como se o toque não tivesse pegado). Fechar uma janela do Repouso limpa só a área dela, sem piscar a tela inteira.
- **Notícia em tela cheia**: a leitura ocupa a tela toda e continua funcionando como janela (× no canto, botão Voltar, Anterior/Próxima). O título não repete mais "Notícia  Noticias".
- **Combinação sugerida de modelos** (Tela de descanso › Modelo › Usar a combinação sugerida): madrugada Mínima, manhã e tarde Completa, noite Grifo do dia. Liga a mudança por horário. **Desfazer a combinação sugerida** volta aos modelos de antes.
- O **Diagnóstico** mostra quando a rede está em espera depois de uma falha e quando o bloqueio usou uma lista pronta.

## 5.3.0
- **Modelo da tela de descanso conforme a hora** (Tela e aparência › Tela de descanso › Modelo): ligue "Mudar o modelo conforme a hora" e escolha um modelo para a madrugada (0 às 5 h), a manhã (5 às 12 h), a tarde (12 às 18 h) e a noite (18 às 24 h). Por exemplo: Grifo do dia à noite e Completa de manhã. A parte sem escolha usa o modelo principal.
- **Grifo do dia ajustável**:
  - **De onde vem** (Livros e leitura): dos livros recentes, como antes, ou só do livro atual. Se o livro atual não tiver grifos, usa os recentes.
  - **Outro grifo**: no painel, toque no trecho do dia para ver o próximo. Vale até a meia-noite; no dia seguinte, volta a escolha normal. A tela de descanso Grifo do dia usa o mesmo.
- **Comentário ao salvar uma notícia**: Salvar abre uma janela para um comentário opcional, que vai no topo da nota como um destaque do Obsidian ("Meu comentário"). **Sem comentário** salva direto, e o pedido pode ser desligado em Avançado › Notícias. Ao reler a nota no Kindle, o comentário aparece no começo.
- **Janela da bateria com gráfico**: o nível de cada dia aparece em barras, no estilo dos cartões do SimpleUI. Se o painel gastar 2% ou mais por hora (medido em pelo menos 1 hora) e a economia de bateria não estiver ligada, a janela sugere ligá-la.
- A primeira cópia para **voltar à versão anterior** (5.2) é guardada nesta atualização.

## 5.2.0
- **Voltar à versão anterior** (Atualização e ajuda › Atualizar plugin): a cada atualização, o Repouso guarda a versão que estava instalada. Se a nova der problema, volte a ela pelo menu, sem internet e sem computador. Configurações, calendários e notícias salvas não mudam, e dá para voltar de novo à nova. Uma cópia estragada não é usada: o Repouso confere cada arquivo antes de trocar. A primeira cópia é guardada na próxima atualização depois desta.
- **Mindwtr sem Wi-Fi**: Feita ✓, Amanhã e + Nova perguntam, quando o Wi-Fi está desligado, se a mudança fica para depois ou se é para ligar o Wi-Fi já.
  - **Enviar depois**: a mudança espera numa fila e vai para o Mindwtr sozinha quando o Wi-Fi conectar (ou na próxima atualização das tarefas), na ordem em que você tocou. A janela Tarefas mostra quantas estão esperando, e a tarefa mostra "Feita: esperando o Wi-Fi".
  - "Amanhã" vale a partir do dia em que você tocou; se o envio atrasar tanto que esse amanhã já passou, a tarefa fica para hoje.
  - Uma tarefa nova nunca aparece duas vezes, mesmo que o envio caia no meio e seja repetido.
- **Testar configuração mais completo**: agora também confere, sem gravar nada:
  - se o servidor do Mindwtr aceita gravação e se protege contra mudanças feitas ao mesmo tempo;
  - se a pasta das notícias salvas aceita gravar;
  - se há grifos para a tela "Grifo do dia";
  - se há uma versão anterior guardada.
- **Conferência com o KOReader no GitHub**: a cada mudança e toda semana, o GitHub lê o código-fonte da última versão estável do KOReader e confere se tudo o que o Repouso usa existe lá.

## 5.1.0
- **Salvar notícias para ler depois**: na janela da notícia, **Salvar** grava a notícia como uma nota em Markdown, com título, fonte, link e datas nas propriedades (no formato do Obsidian) e a etiqueta `noticia`.
  - A pasta é escolhida em Avançado › Notícias › Pasta das notícias salvas. Padrão: `koreader/repouso/salvas`. Escolha uma pasta do cofre do Obsidian sincronizada com o Kindle (por Syncthing, por exemplo) para as notas aparecerem lá.
  - **Salvas** (na janela das Notícias e em Ver agora › Notícias salvas) lista as notas e abre cada uma na mesma janela de leitura, sem internet, mesmo depois que a notícia saiu do feed. **Apagar** remove a nota, com confirmação. O Repouso não apaga nenhuma nota sozinho.
- **Janela da bateria** (Ver agora › Bateria, ou Economia de bateria › Ver consumo da bateria):
  - quanto a bateria ainda dura e o ritmo desde a última recarga;
  - quanto o painel gastou aberto (tempo e porcentagem, fora da tomada; o tempo com o Kindle bloqueado não conta);
  - o nível ao fim de cada dia e o estado da economia de bateria.
- **Tela de descanso "Grifo do dia"** (Tela e aparência › Tela de descanso › Modelo): um trecho que você grifou, em letra grande no meio da tela, com a data e a hora do bloqueio em cima e o livro embaixo. A letra é a maior que deixa o trecho inteiro caber. Sem grifos ainda, mostra a mínima. O grifo é escolhido antes do bloqueio, para o bloqueio continuar rápido.

## 5.0.0
- **Menu mais curto**: em cima ficam só o essencial: Abrir o painel, Ver agora, Configuração guiada, Usar como tela de descanso, Economia de bateria, Modo viagem e Tema. Agenda e tarefas, Clima, Livros e leitura, Notícias e Tela e aparência foram para **Avançado**. Atualização e ajuda continua no fim. Nenhum ajuste mudou de valor, só de lugar.
- **Tarefas do Mindwtr**:
  - **+ Nova** na janela de Tarefas: escreva o título e a tarefa vai para a Caixa de entrada do Mindwtr.
  - **Amanhã** nos detalhes da tarefa (ao lado de Feita ✓): adia para amanhã. Com prazo, o prazo passa para amanhã (o horário é mantido); sem prazo, ela só começa amanhã. Sai do foco de hoje. Pede confirmação antes.
  - A gravação mexe só na tarefa certa: o resto do arquivo do Mindwtr fica igual, byte a byte, e se ele mudou no meio do caminho o Repouso relê e tenta de novo.
- **Notícias para ler sem internet**: depois de baixar as manchetes, com o Wi-Fi já ligado, o Repouso baixa aos poucos o texto completo das que só têm o resumo (até 8 por vez, uma a cada poucos segundos). Para sozinho se o Kindle bloquear, um livro abrir, a economia de bateria ligar ou o Wi-Fi cair. Desligável em Ver agora › Baixar o texto completo aos poucos. O diagnóstico mostra quantas baixou.
- **Menos memória**: toda janela do Repouso (notícia, agenda, tarefas, clima...) solta os textos e as caixas assim que é fechada, em vez de esperar a limpeza geral do KOReader.
- **Conferência com o KOReader**: um teste novo lê o código-fonte do KOReader e confere se todos os módulos e funções que o Repouso usa existem lá, para pegar mudanças do KOReader antes de virarem erro no Kindle.

## 4.8.9
- **Notícias lidas**: o Repouso lembra as 50 lidas mais recentes (antes, 200). Ocupa menos espaço nas configurações, e notícias mais antigas que isso já saíram da lista.

## 4.8.8
- **Leitura das notícias**:
  - **‹ Anterior** e **Próxima ›** passam de uma notícia a outra sem voltar à lista; **Lista** volta às manchetes. A− e A+ ficam na linha de baixo.
  - **Lidas**: a notícia aberta fica marcada. Na lista e na aba Notícias, as lidas aparecem mais claras e com "✓" (o Repouso lembra as 200 mais recentes).
  - **Texto justificado** e **espaço entre linhas** (pequeno, normal, grande) em Ver agora.
- **Relógio na economia de bateria**: com a economia ligada, o painel diz "relógio a cada 5 min" junto da data, para a hora parada não enganar.
- **Pausar a tela do Repouso até reiniciar o KOReader** (Atualização e ajuda › Testes e diagnóstico): enquanto pausada, o Kindle bloqueia com a tela do próprio KOReader. Serve para descobrir se um fechamento vem do Repouso: se o KOReader continuar fechando com ela pausada, a causa está em outro plugin ou no livro aberto. Volta sozinha ao reiniciar.
- **Código mais organizado**: o arquivo principal tinha 3.600 linhas e foi dividido em partes (downloads, diagnóstico, ajudantes do menu, cópia das configurações), sem mudar o funcionamento. Se uma parte faltar numa instalação incompleta, o resto carrega e o diagnóstico diz qual falta.

## 4.8.7
- **Notícias: leitura só na janela**: a notícia abre sempre na janela do Repouso, nunca mais no leitor do KOReader (o botão "Ler artigo" saiu).
  - **A− / A+** na própria janela mudam o tamanho da letra (6 tamanhos), e o tamanho fica guardado. Também em Ver agora › Letra da leitura das notícias.
  - Ao mudar a letra, a leitura continua perto do mesmo ponto do texto.
  - Toque na metade direita do texto para avançar a página, na esquerda para voltar (deslizar também funciona).
  - Com letra grande, parágrafos longos eram cortados com "…". Agora cada parágrafo é dividido em pedaços medidos com a fonte de verdade, e nada some.
  - A memória do texto é liberada ao fechar a janela.
  - O botão **Completo** (antes "Texto completo") baixa a notícia inteira quando só há o resumo.
- **Economia de bateria no painel** (Tela e aparência › Painel › Economia de bateria): desligada, sempre ligada ou automática (padrão: fora da tomada e com a bateria em até 20 %, ajustável). Ligada:
  - o relógio avança de 5 em 5 minutos: 12 montagens da tela por hora em vez de 60;
  - o refresh completo (o que pisca) acontece no máximo uma vez por hora;
  - nada é baixado em segundo plano com o painel aberto (o toque longo ainda atualiza);
  - "Manter sempre acordado" só vale na tomada, para o Kindle poder dormir;
  - o Wi-Fi que o Repouso ligou só para baixar (Atualizar, notícias) é desligado logo depois. Um Wi-Fi que você ligou não é mexido.
  - O diagnóstico mostra se ela está ligada e quantas montagens e atualizações do e-ink o painel fez.

## 4.8.6
- **Aba Notícias no painel**: a quarta aba, ao lado de Hoje, Semana e Tarefas, lista as manchetes mais recentes com o feed e a hora. Um toque abre a notícia para ler. **Todas as notícias ›** abre a janela completa, onde **Grupos** escolhe quais feeds aparecem e **Atualizar** baixa de novo. Sem feeds, a aba explica onde cadastrá-los (feeds locais do RSS Reader ou `repouso/feeds.txt`).
- **Diagnóstico**: mostra o tipo de tela de descanso escolhido no KOReader e avisa quando é "manter a tela como está", com o qual a tela do Repouso pode não aparecer. Use "capa do livro".

## 4.8.5
- **Fechamento do KOReader ao bloquear (Segmentation fault): uma causa possível a menos**: quando outro plugin de tela de descanso (por exemplo o Customisable Sleep Screen) prepara uma imagem antes do Repouso, o Repouso a liberava da memória. Se ela pertencia ao cache desse plugin e ele voltava a usá-la, o KOReader fechava sem mensagem. Agora o Repouso só deixa de usá-la; quem a criou continua responsável por ela.

## 4.8.4
- **KOReader fechando ao bloquear no modo normal (corrigido)**: quando a tela não cabia, a conferência final da 4.8.3 montava a tela de novo e mantinha na memória a tentativa descartada, capas incluídas. Com o framework do Kindle ligado sobra menos memória, e o sistema fechava o KOReader. Agora a tentativa descartada é solta antes de montar de novo.
- **Tela de descanso sem framework (corrigido)**: nesse modo, o Kindle só avisa o KOReader do bloqueio enquanto existe o serviço "framework iniciado". O KOReader cria esse serviço ao abrir, e o Kindle o derruba quando dorme, então do segundo bloqueio em diante nada aparecia e o botão de ligar parava. Agora o Repouso confere o serviço ao acordar e logo depois de abrir, e o recria se ele sumiu (a mesma ideia do plugin SuspendHack). O diagnóstico mostra a situação e quantas vezes o serviço foi recriado.
- **Marcar tarefa como feita no Mindwtr**: na janela da tarefa, o botão **Feita ✓**.
  - O Repouso baixa o `data.json`, muda **só aquela tarefa** e grava de volta. Ela fica concluída, sai do foco e ganha a revisão seguinte, para vencer na sincronização. O resto do arquivo fica igual, byte por byte.
  - Se o celular sincronizou entre baixar e gravar, o servidor recusa a gravação. O Repouso baixa de novo e tenta mais uma vez, sem apagar nada.
  - Tarefas repetidas continuam no app do Mindwtr, porque é ele que cria a próxima.
  - O botão aparece depois da próxima atualização das tarefas.
- **Notícias guardadas por um período**: as manchetes que saem do feed continuam na lista, com o texto já baixado, por 1, 3 (padrão), 7 ou 14 dias. Ajuste em Ver agora › Guardar notícias por.
- **Tarefas de hoje ao lado do clima**: quando o clima é mais alto que o relógio, a sobra embaixo do relógio mostra as tarefas de hoje pelo nome. Um toque abre a tarefa, para marcá-la como feita. Desligue em Agenda › Tarefas de hoje ao lado do clima.
- **Rodapé ajustável (Aparência › Rodapé)**: altura do rodapé (abas e "Bloqueado") e espaço entre o conteúdo e o rodapé. Antes, as páginas Semana e Tarefas e os modelos "mínimo" e "capa" da tela de descanso calculavam a margem de baixo por conta própria, por isso os ajustes anteriores não apareciam nelas. Agora todas as telas usam a mesma conta.

## 4.8.3
- **Bloquear com o livro aberto e a tela não aparecer**: o Repouso agora espera o e-ink terminar de desenhar a tela de descanso antes de devolver o controle ao KOReader. Sem o framework do Kindle, nada segura o sono. Outros plugins também trabalham logo depois do bloqueio, por exemplo a exportação automática do Tomedown. Sem essa espera, o Kindle podia dormir com a página do livro ainda na tela.
- **Margem de baixo**: mais respiro entre o conteúdo e as abas (ou o rodapé "Bloqueado"). Uma conferência final mede tudo com as fontes de verdade e, se passar da altura, remonta com a agenda mais curta e sem o trecho do dia. Assim nada empurra as abas para a borda.
- **Tela de descanso mais limpa**: o livro atual e no máximo duas sugestões.
- O aviso do modo sem framework aparece só uma vez.

## 4.8.2
- **Tela congelada depois de bloquear com o livro aberto (corrigido)**: uns 3 segundos depois de acordar, o Repouso fazia a atualização automática (calendários, tarefas e clima) tudo de uma vez, com a tela parada até terminar. Logo depois de acordar, o Kindle informa que o Wi-Fi está conectado antes de ele funcionar de verdade. Cada pedido podia então ficar esperando até o tempo limite, e o KOReader não respondia nem ao botão de ligar. Agora:
  - **com um livro aberto, não há atualização automática**. Ela acontece ao fechar o livro ou ao abrir o painel;
  - fora do livro, ela espera 20 segundos depois de acordar, para o Wi-Fi reconectar;
  - ela roda **em etapas** (cada calendário, as tarefas, o clima), com a tela respondendo entre elas;
  - ela para se o Kindle for bloqueado ou um livro for aberto no meio;
  - ela usa **tempos limite curtos**: uma conexão morta desiste em 6 segundos, não em 30.
  - A atualização que você pede (Atualizar) continua igual, com a mensagem "Atualizando…".
- O registro anota quando a atualização automática começa: se a tela ainda congelar, ele mostra onde.
- **Aviso do modo sem framework**: ao abrir o KOReader pelo item "KOReader (no framework)" do KUAL, o Repouso avisa que, nos Kindles com firmware 5.x, esse modo é conhecido por travar ao bloquear. A tela de descanso não aparece e o botão de ligar para de responder. É um problema do KOReader e do Kindle, não do plugin: abra pelo item "KOReader" normal. O diagnóstico também mostra isso.

## 4.8.1
- **Bloqueio com o livro aberto (travamento)**:
  - Antes de mostrar a tela de descanso, o KOReader prepara a dele. Na configuração padrão ("capa do livro"), isso renderiza a capa do livro aberto em tamanho real, uma imagem de vários MB. O Repouso trocava a tela, mas essa imagem ficava na memória junto com a tela dele. Com o livro ocupando memória, o Kindle Basic 3 podia ficar sem RAM e o KOReader caía.
  - Agora, quando o Repouso assume a tela, esse preparo é pulado. Se a tela do Repouso falhar, o preparo original roda e aparece a proteção padrão do KOReader. Desligar e reiniciar continuam com o KOReader.
  - Lendo em **paisagem**, a tela de descanso gira para retrato antes de ser montada, como o KOReader faz, e a rotação volta ao desbloquear.
  - Antes de montar, a memória é aliviada se estiver baixa, e os toques ficam liberados para o desbloqueio, como no KOReader.
- **KOReader sem framework**: o registro de início e o diagnóstico mostram se o KOReader foi aberto sem o framework do Kindle e quanta memória está livre. O Repouso já ajusta o uso de memória (capas) pela memória livre real, então aproveita a memória extra sem configuração.
- **Livros com capa no painel**: com os cartões de leitura e a agenda na mesma página, os livros viravam uma lista sem capas. Agora aparecem em formato compacto: o livro atual e a próxima leitura lado a lado, com a capa pequena e, ao lado, título, autor e progresso (ou o motivo da sugestão).

## 4.8.0
- **Painel e tela de descanso diferentes à primeira vista**:
  - a **tela de descanso** (Kindle bloqueado) ganhou um rodapé com um cadeado e como voltar. Ele segue a configuração do KOReader (*Proteção de tela › Manter a tela de descanso*): "aperte o botão de ligar", "toque na tela" ou "faça o gesto de saída". Vale nos três modelos (completa, capa e mínima);
  - o **painel** (aberto por você) continua com as abas Hoje/Semana/Tarefas no mesmo lugar e com as áreas tocáveis.
  - O rodapé pode ser desligado em *Tela de descanso › Rodapé "Bloqueado"*.

## 4.7.1
- **Capa do livro atual listrada (corrigido)**: ao reduzir uma capa, o KOReader libera a imagem original, a menos que se peça o contrário. O Repouso guardava essa original e, ao reduzi-la de novo em outro tamanho (outra página do painel, tela de descanso), lia memória já liberada. Era a mesma causa da capa embaralhada na tela de emergência.
- **Respiro embaixo**: mais espaço entre os livros e a barra das páginas (Hoje, Semana, Tarefas).
- **Cada cartão de leitura abre a sua janela**:
  - **Hoje**: a nova janela *Leitura de hoje*, com o tempo, as páginas, a meta, a hora da primeira e da última leitura e os livros lidos hoje.
  - **Média diária**: a *Leitura da semana*.
  - **Sequência**: a nova janela *Sequência*, com a sequência atual, a maior e as últimas 5 semanas em pontos.
  - Com o Reading Insights: a visão geral, o mapa de leitura e a sequência dele. A meta do ano abre a estante do ano dele.
- **Nota do livro redesenhada**:
  - no topo, o autor e os números (quanto já leu, grifos, favoritos);
  - cada grifo vira uma citação com um filete à esquerda, a página por extenso embaixo e a sua anotação em destaque ("Sua nota");
  - filetes finos separam os grifos, e os capítulos aparecem como rótulos;
  - grifos longos mostram até 14 linhas (eram 9).
  - A janela do livro ganhou a barra de progresso e o mesmo estilo de citação no último grifo.

## 4.7.0
Versão de estabilidade: todas as funções continuam (notícias, nota do livro), com as correções da 4.6.x e uma revisão do plugin inteiro.
- **Rede de segurança na montagem da tela**: antes de desenhar, o Repouso recalcula as medidas de todos os blocos do painel, da tela de descanso e das janelas. Se algum bloco ainda receber um texto depois de medido (a causa dos fechamentos da 4.6.0), ele aparece no lugar certo em vez de fechar o KOReader.
- **Reading Insights** (se instalado; **Seções e widgets › Usar o Reading Insights**):
  - tocar nos cartões de leitura abre a janela dele (se ela falhar, abre a do Repouso);
  - a meta do ano vem dele quando a do Repouso está em 0;
  - a contagem de livros terminados no ano é a mesma que ele mostra.
  - Só leitura: nada é alterado no Reading Insights.
- **Calibre e séries**:
  - o livro atual mostra a posição na série ("3 de 5 · Saga");
  - a sugestão do próximo volume mostra o mesmo, e a série lida mais recentemente vem primeiro;
  - livros enviados pelo Calibre sem fio nos últimos 7 dias aparecem entre as sugestões ("Chegaram 2 do Calibre").
- Correções:
  - um motivo longo na lista de sugestões (sem capas) invadia o título; agora ele é cortado;
  - ao fechar um livro, o pré-cálculo agendado deixa de segurar o leitor fechado na memória.

## 4.6.3
- **Correção da causa dos fechamentos** (achada no `crash.log`): dois blocos da tela mediam uma linha e só depois incluíam mais um texto nela. O KOReader guarda as medidas da primeira vez, e o texto incluído depois ficava sem posição. Ao desenhar, o KOReader fechava (no painel e na pré-visualização) ou a tela de descanso caía na de emergência (no bloqueio), dentro e fora do livro. Os dois blocos eram:
  - os **cartões de leitura** ("13 min", "17 páginas");
  - o **gráfico das próximas 12 horas** do clima, quando havia chuva prevista.
- Os testes agora desenham as 500 telas de dados extremos imitando esse comportamento do KOReader, e falham se qualquer bloco receber um texto depois de medido.
- **Tela de emergência**: a capa vem direto do cache de capas do KOReader (na 4.6.1 aparecia embaralhada) e o título e o autor usam o mesmo texto simples da data.

## 4.6.2
- **Botão do Repouso nas Ações rápidas do SimpleUI**: o painel abre só depois que o SimpleUI termina de tratar o toque, e com a memória já recolhida. Se a memória estiver baixa (a tela inicial do SimpleUI fica aberta por baixo com as capas dela), as capas guardadas pelo Repouso são liberadas antes de montar.
- Um erro ao desenhar o painel não fecha mais o KOReader: aparece uma mensagem com o erro (toque para fechar), e ele fica no diagnóstico.
- O registro (`koreader/repouso/.cache/repouso.log`) anota cada passo ao abrir o painel ("abrindo", "montado", "pintado"), com a memória livre. Se o KOReader ainda fechar, a última linha mostra onde parou.

## 4.6.1
- **Correção (KOReader fechava fora do livro)**: na 4.6.0, com a biblioteca ou a tela inicial do SimpleUI aberta, a pré-visualização da tela de descanso, o botão do Repouso nas Ações rápidas e o bloqueio fechavam o KOReader (voltava para o Kindle). Saiu o "ensaio" automático do bloqueio, da 4.5.0: ele montava a tela de descanso inteira por trás logo depois de fechar um livro, junto com a tela inicial do SimpleUI. As notícias e a nota do livro agora só carregam quando você as abre.
- O modo seguro que liga sozinho depois de uma falha é desligado uma vez ao instalar esta versão, para a tela completa voltar. Se você o ligou à mão no menu, ele continua ligado.
- **Tela de emergência com o livro**: quando a tela de descanso não consegue ser montada, a tela de emergência mostra agora a capa e o título do livro que você está lendo, além da data, da hora do bloqueio e da bateria.
- **Ícone das Ações rápidas**: voltou o Kindle com relógio, de linha fina. A lua da 4.1.0 confundia com o modo escuro.
- **Notícias com o texto completo**: tocar numa manchete abre a notícia inteira. Quando o feed já traz o texto todo, ele fica guardado para ler sem internet. Quando o feed só traz o resumo, o Repouso baixa a página daquela notícia na hora (com o Wi-Fi ligado), tira menus e rodapés e guarda o texto. Sem Wi-Fi aparece o resumo, com o botão **Texto completo**. Nada é baixado em segundo plano além das manchetes.

## 4.6.0
- **Notícias (RSS)**: em **Ver agora › Notícias**, as manchetes dos grupos de feeds que você escolher (botão **Grupos**), separadas por dia, com o feed e a hora; toque numa para ler o resumo. A lista de feeds é a do plugin **RSS Reader**, com os mesmos grupos (sem ele, `repouso/feeds.txt`). Com o RSS Reader, **Ler artigo** abre a notícia inteira no KOReader.
- As notícias baixam no **Atualizar** da janela e, sozinhas, só com o Wi-Fi já ligado, no máximo a cada 3 horas e um feed por vez (a tela não trava). O que já foi baixado fica para ler sem internet. Também nas Ações rápidas do SimpleUI e nos gestos.
- O ensaio do primeiro bloqueio (4.5.0) não se repete mais a cada download: só quando muda uma configuração ou o dia.
- Saiu o arquivo de exemplo da contagem regressiva (a função saiu na 4.0.2).

## 4.5.1
- Correção: na janela da nota do livro, cada grifo reservava espaço para nove linhas, mesmo curto, e a nota se espalhava por muitas páginas. Agora cada grifo ocupa só as linhas do texto. O último grifo nos detalhes do livro também deixou de reservar seis linhas vazias.

## 4.5.0
- **Nota do livro**: com o plugin **Tomedown**, o Repouso mostra a nota que ele grava de cada livro: a situação, o seu texto de "Minhas notas" e os grifos por capítulo, com a página, ★ nos especiais e a sua anotação. Abre pelo botão **Nota** nos detalhes do livro (toque longo) ou em **Ver agora › Nota do livro atual**. Só leitura e sem internet: nada é alterado.
- **Primeiro bloqueio mais rápido**: no primeiro bloqueio depois de abrir o KOReader, a tela de descanso carregava fontes, ícones e capas na hora, e o Kindle continuava mostrando a tela anterior (por exemplo, a tela inicial do SimpleUI) até ela ficar pronta. Agora ela é montada uma vez, fora da tela, alguns segundos depois de abrir o KOReader (e de novo a cada dia ou quando as configurações mudam). O tempo desse ensaio aparece em Testes e diagnóstico › Diagnóstico.
- **Pontas soltas**: a página **Leitura** (fora desde a 4.0.1) e o **marcar tarefa como feita** (desligado desde a 4.0.2) saíram de vez, com o código, os textos e a opção guardada. A leitura da semana continua nos cartões, nas barras da página Semana e na janela Leitura da semana; as tarefas do Mindwtr são só leitura.

## 4.4.0
- **Quanto falta para a meta**: com a meta diária ligada, o alto da tela mostra "faltam 12 min para a meta" (no lugar de "18 de 30 min hoje"), e o cartão Hoje, "faltam 12 min". No modo foco de leitura, o aviso aparece ao lado de "Hora de ler". Cumprida a meta, "meta cumprida".

## 4.3.0
- **Semana de leitura em barras** na página Semana: os minutos de cada um dos últimos 7 dias (hoje em negrito), com o total e a média. Toque nas barras para abrir a leitura da semana. Desligue em Seções e widgets › Semana de leitura em barras.
- **Progresso dos projetos** na página Tarefas: cada projeto com "7 de 9" e uma barra.
- Correção: na 4.2.0, os pontos do gráfico do clima e da sequência podiam ficar sem tamanho no Kindle (o KOReader ignora a largura pedida ao medir). Agora o tamanho vem do próprio ponto.
- Estabilidade: um teste novo monta 500 telas com dados extremos (vazios, textos enormes, números absurdos, paisagem, letra grande, tema escuro) e falha em qualquer erro.

## 4.2.0
- **Cartões de leitura no painel**, como os do SimpleUI: **Hoje** (tempo e páginas lidas), **Média diária** (últimos 7 dias) e **Sequência** (dias seguidos, com um ponto por dia da semana). Toque num cartão para abrir a leitura da semana. Com os cartões, os livros do painel aparecem em lista (o livro atual e uma sugestão), para a agenda continuar com espaço. Desligue em Tela e aparência › Seções e widgets › Cartões de leitura no painel.
- **Gráfico das próximas 12 horas no bloco do clima**: um ponto por hora na altura da temperatura e barras da chance de chuva, no lugar dos próximos dias. Sem a previsão por hora, voltam os dias. Desligue em Clima › Gráfico das próximas 12 horas.

## 4.1.0
- **Visual no estilo do SimpleUI**: rótulos das seções em maiúsculas espaçadas ("PRÓXIMAS LEITURAS"), todo o texto em preto, menos linhas divisórias e mais respiro entre as seções. A fonte segue a da interface do KOReader (com a variante em negrito dela), então o painel combina com a tela inicial do SimpleUI.
- **Barra de abas embaixo do painel**: ícone e nome de cada página (Hoje, Semana, Tarefas); a página atual fica em negrito com um traço em cima. Deslizar para os lados continua trocando de página.
- **Ícones novos**, do pacote Solar (480 Design, licença CC BY 4.0): clima, abas e ações rápidas.
- **Menu mais curto**: as janelas ficaram em **Ver agora** (agenda, tarefas, previsão e leitura da semana), e o menu principal cabe numa página só. Em **Atualização e ajuda**, as medições e o modo seguro foram para **Testes e diagnóstico**, e exportar/importar para **Cópia das configurações**.
- Semana: os dias livres aparecem com a primeira letra maiúscula ("Dom, 13 dez · livre").

## 4.0.2
- **Sem espaço vazio**: com a agenda escondida no painel, as tarefas do Mindwtr ocupam o meio da tela. A página Semana mostra também os dias livres (numa linha discreta) e, se sobrar espaço, os eventos da semana seguinte. A página Tarefas ganhou "Próximos prazos", "Aguardando" e o andamento dos projetos.
- **Contagem regressiva removida** (painel, tela de descanso, menu e resumo da manhã). As contagens salvas são apagadas das configurações.
- **Marcar tarefa como feita desligado por enquanto**: na 4.0.1 fechou o KOReader num Kindle Basic 3. O botão "Feita ✓" e a opção do menu voltam quando a causa for achada.

## 4.0.1
- A página **Leitura** do painel saiu por enquanto: na 4.0.0 ela fechou o KOReader num Kindle Basic 3. O painel fica com Hoje, Semana e Tarefas até a causa ser achada. Os minutos da semana continuam na janela **Leitura da semana** (toque nas estatísticas no alto da tela).
- Janela de um dia (toque num dia do mês): o título mostra a data inteira ("domingo, 13 de dezembro") e a lista traz só aquele dia, sem as linhas "sem eventos" dos outros dias.
- O registro do plugin anota os passos ao trocar de página do painel, para achar onde algo trava.

## 4.0.0
- **Painel com páginas**: Hoje, Semana, Tarefas e Leitura. Deslize o dedo para os lados ou toque nos nomes embaixo. Leitura mostra o livro, os minutos de cada um dos últimos 7 dias, as metas e o trecho do dia. Desligue em Tela e aparência › Painel.
- **Modelos da tela de descanso** (Tela e aparência › Tela de descanso › Modelo): Completa (como antes), Capa (o livro em leitura em tamanho grande, com o progresso) e Mínima (data, hora do bloqueio, próximo compromisso e bateria; a mais rápida).
- **Meta do ano**: "2026: 17 de 24 livros", com uma barrinha (Seções e widgets › Meta do ano).
- **Gráfico das próximas 24 horas** na janela do clima: temperatura e chance de chuva hora a hora.
- **Tamanho da letra**: pequena, média ou grande (Tela e aparência › Aparência). Com letra grande e pouco espaço, os livros aparecem em lista, sem capas.
- **Inglês e espanhol**: as telas, as janelas e os principais itens do menu seguem o idioma do KOReader (ou o escolhido em Aparência › Idioma). Quem já usava o plugin continua em português. As explicações longas do menu ficam em português.
- **Calendários CalDAV** (Nextcloud, Fastmail…): escreva `caldav ` antes do endereço do calendário; usuário e senha vêm do servidor de mesmo endereço no Armazenamento em nuvem do KOReader.
- **Marcar tarefa do Mindwtr como feita** (desligado de início): com a opção ligada, a janela da tarefa ganha o botão "Feita ✓". O plugin só grava se o arquivo não mudou no servidor nesse meio-tempo.
- **Medir o desempenho**: monta a tela de descanso 10 vezes e mostra a média, o melhor e o pior caso e a memória livre.
- O diagnóstico conta os eventos com repetições que o plugin não sabe expandir (aparecem só na primeira data).
- Limpeza: saiu a cópia automática da pasta antiga `koreader/dashboard/` (quem vem da versão `dashboard.koplugin` instala a 3.10.1 antes, ou copia à mão); o limite de pouca memória agora é 3% da RAM (entre 12 e 40 MB); a tela de descanso foi para um arquivo próprio (`repouso_lock.lua`), e se ele faltar o plugin continua funcionando.

## 3.10.1
- Bloqueio mais rápido à noite: a linha "Amanhã: …" e o resumo da manhã reaproveitam a agenda já calculada, em vez de refazer as repetições dos calendários na hora de bloquear.
- Bateria em dias: oscilações de 1–2% do sensor não zeram mais a conta (só uma recarga de verdade).
- Toque longo no relógio com o modo noturno do KOReader ligado: o primeiro toque já troca o tema.
- Toque longo para atualizar: se o painel fechar durante o download, ele não é redesenhado à toa; o aviso "Sem internet" também não aparece depois de sair do painel.
- Se o arquivo do menu faltar (instalação manual incompleta), o plugin continua funcionando e o menu explica como resolver.

## 3.10.0
- Convites que você recusou no Google Agenda somem da tela e das janelas (dá para desligar em Agenda e tarefas).
- À noite, a tela de descanso mostra o primeiro compromisso: "Amanhã: 08:00 Reunião".
- Bateria em dias na tela de descanso: "Bateria 86% · ~22 dias", pelo ritmo desde a última recarga.
- Janela do mês com o botão Semana (os próximos 7 dias em lista).
- No painel, toque longo no relógio troca entre claro e escuro.
- Tocar em "atualizado 21:10" sem internet agora avisa que os dados continuam os mesmos.
- Correção: o rótulo "CONTINUAR ›" / "LENDO AGORA" podia ficar trocado depois de abrir o painel de dentro de um livro.
- Testes da virada da meia-noite no painel. O menu foi para um arquivo próprio (repouso_menu.lua), sem mudar nada no uso.

## 3.9.0
- Faixa da semana, contagem regressiva e meta da semana entram nas listas "O que aparece no painel / na tela de descanso".
- Tela de descanso com ordem própria das seções e a opção "À noite, só livro e leitura".
- Painel: "CONTINUAR ›" abre o último livro; "atualizado 21:10" no canto, e o toque atualiza tudo.
- Se a tela de descanso falhar duas vezes, aparece uma tela de emergência (data, hora do bloqueio e bateria) antes da imagem do KOReader.
- Diagnóstico com um resumo de uma linha no topo.
- Correção: "Tarefas do dia" ficava marcada sem aparecer quando o resumo de hoje estava desligado; agora fica cinza.
- Correção: com pouca memória o tempo todo, as capas eram descartadas e decodificadas de novo a cada 10 minutos; agora as telas ficam sem capas até a memória voltar.
- As opções "Fora da leitura" da 3.7.0 são apagadas das configurações; "Usar como tela de descanso" fica só em Tela e aparência › Tela de descanso.

## 3.8.0
- Dois usos, com nomes claros: o **painel** é o que você abre (menu, gesto ou ação rápida do SimpleUI); a **tela de descanso** é o que aparece quando o Kindle bloqueia. Antes eram "tela de descanso" e "proteção de tela".
- Cada um escolhe as próprias seções: Tela e aparência › Seções e widgets › "O que aparece no painel" e "O que aparece na tela de descanso" (clima, agenda, tarefas do dia, livros, estatísticas, trecho do dia).
- Novo submenu Tela e aparência › Tela de descanso, com tudo do bloqueio num lugar só.
- O painel não abre mais sozinho: saíram as opções "Fora da leitura" da 3.7.0. Bloqueado, o Kindle sempre mostra a tela de descanso do Repouso (se "Usar como tela de descanso" estiver ligado).

## 3.7.0
- Painel pessoal fora da leitura (menu "Fora da leitura", tudo desligado de início): abrir a tela de descanso ao fechar o livro, ao acordar sem livro aberto ou ao iniciar o KOReader na biblioteca. Com o SimpleUI instalado essas opções ficam desligadas para não cobrir a tela dele; use a ação rápida "Repouso" do SimpleUI.
- "Proteção de tela só fora da leitura": com um livro aberto, o Kindle mostra a proteção de tela normal do KOReader (ou a do SimpleUI).
- Faixa da semana sob a data: os sete dias, com um ponto nos dias que têm evento.
- Toque no relógio ou na data para ver o mês inteiro; toque num dia marcado para ver os eventos dele.
- Lembrete "Em 10 min" também para tarefas do Mindwtr com hora.
- Esconder eventos por palavra (Agenda e tarefas), por exemplo "aniversário" ou "plantão".
- Depois de atualizar, o plugin oferece reiniciar o KOReader e reinicia sozinho em 1 minuto se a tela de descanso estiver aberta e ninguém mexer (dá para desligar).
- "Testar a velocidade do bloqueio" (Atualização e ajuda) mostra o tempo de cada etapa sem bloquear o aparelho.
- Com pouca memória livre, as capas guardadas são descartadas antes que o Kindle fique lento.
- O aviso automático "bloqueio lento" some depois de 3 horas.

## 3.6.0
- Contagem regressiva sem digitar datas: "Nova contagem…" abre as rodinhas da data e depois pede o nome (uma vez ou todo ano). Cada contagem aparece no menu; toque para apagar.
- "Contar os dias" na janela de um evento da agenda cria a contagem com um toque.
- O aviso de nova versão não abre mais por cima do resumo da manhã ou de outra janela: espera ela fechar.

## 3.5.0
- Contagem regressiva: "Viagem · faltam 12 dias" sob a data (Agenda e tarefas › Contagem regressiva, ou o arquivo contagem.txt). Toque para ver todas.
- Resumo da manhã: a primeira tela de descanso do dia, entre 5 h e 11 h, mostra os eventos, as tarefas e o tempo de hoje em letras grandes.
- Meta da semana na proteção de tela: "Semana: 3 h 10 de 3 h 30" com uma barrinha.
- Modo viagem: sem clima e sem downloads automáticos, para a bateria durar mais longe do Wi-Fi.
- Exportar e importar as configurações (Atualização e ajuda), para reinstalar ou trocar de Kindle.
- Calendários com símbolos (● ◆ ▲) no lugar do nome, com legenda ao lado de AGENDA.
- Tempo do bloqueio no canto da tela acordada; acima de 2 s, o aviso "bloqueio lento" aparece sozinho.
- A tela acordada reaproveita o bloco dos livros de um minuto para o outro, em vez de montá-lo de novo.
- README do GitHub mais curto; o guia completo foi para docs/manual.md.

## 3.4.0
- Menos trabalho a cada minuto na tela acordada: capas reduzidas uma vez só, calendarios.txt e a lista "para ler" relidos só quando mudam.
- Com o clima, a agenda ou um menu aberto por cima, o relógio não pisca mais a janela a cada minuto; a tela atualiza quando a janela fecha.
- Calendários grandes ocupam menos memória: eventos únicos que já passaram saem da lista (os que se repetem ficam).

## 3.3.1
- Bloqueio mais rápido: a tela de repouso é desenhada uma vez só (antes era desenhada duas vezes, uma delas só para testar).
- As estatísticas de leitura não varrem mais o histórico inteiro a cada bloqueio: o que só muda uma vez por dia fica guardado.
- A lista "para ler" é reaproveitada no bloqueio, sem ler as coleções de novo.
- Diagnóstico mostra quanto tempo a última tela de bloqueio levou para aparecer, etapa por etapa.

## 3.3.0
- Bateria abaixo de 10% na proteção de tela: faixa preta "Bateria 8% · carregue o Kindle" no alto.
- Toque num evento da agenda, direto na tela, para ver os detalhes (o resto da agenda continua abrindo a semana).
- Toque na linha da lista ("Lista 1 de 4: Leite · Pão") para abrir a própria tarefa com todos os itens.
- Previsão por hora na janela do clima: próximas 12 horas, de 2 em 2 horas, com ícone, temperatura e chuva.
- Contextos nos projetos do Mindwtr: "@casa 2 · @mercado 1" em cada projeto e o total no alto.
- O aviso de nova versão não aparece mais por cima de um livro aberto: espera você fechar o livro.
- O arquivo feriados.txt só é lido de novo quando muda.
- Diagnóstico com a versão do KOReader e a memória livre.

## 3.2.0
- Aviso de nova versão ao abrir: com internet, abrir a tela do Repouso (ou o KOReader) avisa na hora se há versão nova, com as novidades, uma vez por sessão.
- "nova versão 3.2.1" em negrito no canto da tela acordada enquanto houver atualização; toque para ver e instalar.
- Barra do alto (bateria, leitura, "Em repouso") mais escura e em letra um pouco maior; os demais textos de apoio (datas, etiquetas, autores) também ficaram mais escuros.
- Resumo de hoje numa linha só: tira o "próximo" antes de cortar o nome do evento ("1 evento hoje · 22:30 Revisar relatório…").

## 3.1.3
- Atualização sempre de uma versão só: o plugin baixa todos os arquivos do mesmo commit do GitHub. Antes, nos primeiros minutos depois de uma versão nova, o cache do GitHub podia entregar arquivos da versão anterior misturados.
- O aviso de nova versão aparece na hora, sem esperar o cache do GitHub.

## 3.1.2
- Aviso de nova versão numa janela com páginas: todas as novidades aparecem inteiras, sem cortar no meio da palavra e sem passar da tela.
- Se a verificação automática falhar (Wi-Fi instável), tenta de novo em 2 horas, em vez de esperar até o dia seguinte.
- A pasta temporária da atualização é apagada depois de instalar.

## 3.1.1
- Hora na proteção de tela: com o Kindle bloqueado, a tela não muda e um relógio grande ficava parado. Agora a data fica em destaque com "bloqueado às 21:47" numa linha discreta (Tela e aparência › Aparência › Hora na proteção de tela: também "Só a data" ou o relógio de antes). Na tela de descanso acordada o relógio continua andando.

## 3.1.0
- Feriados do seu estado (Agenda e tarefas › Feriados › Estado) e da sua cidade, num arquivo `feriados.txt` ("23/03 Aniversário da cidade").
- Calendários na tela: esconda um calendário no fim de semana (ex.: Trabalho) ou sempre; a janela da agenda continua com tudo.
- Prazo dos projetos do Mindwtr: "faltam 8 dias", "vence hoje" ou "atrasado há 3 dias".
- Tarefas atrasadas contadas e em destaque: "4 tarefas para hoje · 1 atrasada".
- Aviso de calor e frio no painel do clima ("Calor forte hoje: até 36°"), com limites ajustáveis; sem ele, UV muito alto.
- Índice UV na janela do clima ("UV 9 (muito alto)").
- "agora: Aula (termina em 20 min)" no resumo de hoje.
- Dias livres na agenda da semana: "Quarta 16-12 · sem eventos".
- Leitura da semana: risco da meta em cada barra e os livros terminados no mês.
- Testar configuração: confere calendários, Mindwtr e clima e diz o que precisa de ajuste, sem mexer na tela.
- Menos bateria: o lembrete e o resumo de hoje também se atualizam só na faixa deles.
- Cache mais limpo: cópias de calendários removidos e arquivos temporários esquecidos são apagados (uma vez por dia); o diagnóstico mostra o tamanho do cache.

## 3.0.1
- Itens da agenda abrem: toque num evento para ver título completo, horário, local, calendário e descrição (sem HTML nem links de reunião).
- Tarefa do Mindwtr na agenda abre direto os detalhes da tarefa, com "‹ Agenda" para voltar.
- Lista do foco com várias tarefas em foco: pula as sem lista ou completas e escolhe pelo prazo, depois pela prioridade; mostra o nome da tarefa e "+1 lista".
- Correção: modo foco com início igual ao fim não deixa mais a tela sem agenda o dia todo.
- Correção: a configuração guiada fechada sem "Pronto" não reaparece sozinha.

## 3.0.0
- Lista da tarefa em foco na tela: "Lista 2 de 5: Leite · Pão", só com o que falta.
- Projetos do Mindwtr: botão Projetos na janela de tarefas, com "4 de 9 feitas" e o que falta em cada um.
- Leitura da semana: minutos por dia, total e meta cumprida; toque nas estatísticas no alto da tela.
- Feriados nacionais na agenda, calculados no Kindle (sem repetir os que o calendário já traz).
- Modo foco de leitura: no horário escolhido, só relógio, clima e livros ("Hora de ler").
- Guarda-chuva no lembrete: avisa se vai chover durante um evento com local.
- Ícones noturnos: lua no lugar do sol depois do pôr do sol.
- Menos bateria: a cada minuto, o e-ink atualiza só a faixa do relógio quando nada mais mudou.
- Configuração guiada: cidade, calendários, Mindwtr e fonte do clima, passo a passo.
- Menu reorganizado em grupos: Agenda e tarefas, Clima, Livros e leitura, Tela e aparência, Atualização e ajuda.
- Erros com a solução: "HTTP 403 → a URL secreta pode ter mudado…".
- As novidades aparecem antes de atualizar o plugin.

## 2.10.0
- Pirate Weather como fonte opcional do clima, com volta automática ao Open-Meteo.
- Tarefas do Mindwtr têm prioridade sobre as cópias sincronizadas no Google Agenda.
- Bateria na tomada aparece como "Carregando 19%".

## 2.9.1
- Margem de baixo igual à de cima; mais respiro entre os rótulos e as capas.
- Capas crescem quando sobra espaço.

## 2.9.0
- Tarefas com prazo na agenda, chuva por hora, relatório para enviar, aviso de dados antigos.
