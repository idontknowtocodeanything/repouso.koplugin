# Novidades do Repouso

## 7.5.5
- **Por vir · próximos 7 dias, como no Mindwtr**: a visão da 7.5.4 (por prazo, numa janela à parte) saiu. Agora a seção **POR VIR · PRÓXIMOS 7 DIAS (N)** fica dentro da lista de Tarefas, logo depois das próximas ações, e também na página Tarefas do painel. Ela segue a regra da tela Foco do Mindwtr: próximas ações que começam depois de hoje e até o 7º dia seguinte, em ordem de início e depois de título. Cada tarefa mostra o projeto, os contextos, o prazo e o progresso da lista (por exemplo, "lista 0/6"), e abaixo **→ Início: Amanhã · 14:00**. Um toque abre os detalhes.

## 7.5.4
- **Próximos 7 dias (Mindwtr)**: no alto da janela Tarefas, **Próximos 7 dias · N tarefas ›** abre o que vem por aí, dia a dia (Hoje, Amanhã, sex, 19 dez…): cada tarefa no dia do prazo ou, sem prazo nesse intervalo, no dia em que começa ("começa"). Atrasadas continuam em Para hoje. O toque abre os detalhes, e **‹ 7 dias** volta.

## 7.5.3
- **Lista da tarefa com toque**: nos detalhes de uma tarefa do Mindwtr, um toque num item da lista marca ✓ ou desmarca ○, na hora. Alguns segundos depois do último toque, todos os itens mudados vão para o Mindwtr numa gravação só, em segundo plano. Sem Wi-Fi, eles esperam na fila e vão com a próxima atualização das tarefas; enquanto isso, a janela mostra o que você marcou.

## 7.5.2
- **Manchete em destaque de volta** na aba Notícias, logo abaixo dos botões **Jornal do dia** e **Atualizar**.
- **Sem "Destacar" no Jornal do dia**: ao selecionar um trecho do jornal, o botão Destacar não aparece mais (o jornal é refeito a cada dia, e o grifo ficaria num arquivo que some). Nos livros, a seleção continua igual.

## 7.5.1
- **Tela de descanso sempre por cima**: a 7.5.0 marcava só a tela de descanso do Repouso. Quando o KOReader mostrava a dele (outro modelo, ou o Repouso deixando a vez), uma janela do painel ainda podia ficar na frente. Agora toda tela de descanso fica acima das janelas.
- **Jornal do dia e Atualizar maiores**, com borda, no alto da aba Notícias.
- **Galeria sem distorção**: cada figura mantém a proporção original e cabe inteira na tela. O tamanho é lido do cabeçalho da imagem antes de abrir; imagens com mais de 12 megapixels não são abertas.
- **Obsidian opcional**: **Integração com o Obsidian** (nos Ajustes da aba Notas e em Avançado › Cofre do Obsidian) liga e desliga o cofre. Desligada, a aba Notas fica só com as notas locais, que ocupam a página inteira, sem sincronização nem TaskNotes. A pasta e o servidor escolhidos ficam guardados para quando você ligar de novo.
- **Ligações e grafo nas notas locais**: `[[ligações]]` entre notas locais abrem com um toque, e **Ligações** e **Grafo** funcionam como no cofre, com um índice separado.
- **Ligação sublinhada**: na leitura de uma nota, o nome da ligação que abre com um toque aparece sublinhado. Ao copiar um trecho, o sublinhado não vai junto.
- **Botões da aba Notas** com borda e do mesmo tamanho.

## 7.5.0
- **Nunca reinicia sozinho depois de atualizar**: o aviso agora pergunta **Reiniciar agora** ou **Depois**, sem contagem regressiva. Nada muda até você tocar.
- **Cofre grande sem "tempo esgotado"**: o Repouso pede a lista do cofre inteiro numa consulta só. Se o servidor não aceitar, lista pasta por pasta. Se o tempo acabar no meio, guarda o que já listou e continua de onde parou na próxima sincronização (por até 15 minutos). Enquanto a lista não fica completa, nenhuma nota é apagada.
- **Nota que falhava com "wantread"**: o download tenta mais uma vez, com mais paciência, antes de desistir.
- **Dataview simples**: blocos ```` ```dataview ```` com `LIST` e `TABLE`, `FROM "pasta"` ou `#etiqueta`, `WHERE`, `SORT` e `LIMIT` viram o resultado dentro da nota. Os campos vêm das propriedades, de `campo:: valor` e de `file.name`, `file.mtime` e os outros `file.*`. Blocos `dataviewjs` (JavaScript) só mostram um aviso.
- **Obsidian Bases**: arquivos `.base` agora sincronizam e abrem em tela cheia, como tabela ou cartões, com filtros, ordem, limite e fórmulas simples. **Vista…** troca entre as vistas do arquivo, e o toque numa linha abre a nota. `![[arquivo.base]]` dentro de uma nota mostra a primeira vista.
- **Ligações com um toque**: numa nota, um item de lista, uma linha de tabela ou um parágrafo curto com uma `[[ligação]]` abre a nota ligada, e **‹ Voltar** volta. No fim da nota aparece quantas notas apontam para ela. Só o toque exato abre a ligação; o resto da tela continua virando a página.
- **Jornal do dia, de novo**: a 7.4.2 procurava no histórico o caminho do jornal escrito de outro jeito e não achava a entrada. Agora toda entrada que é um jornal sai do histórico. Ao fechar o jornal, você volta à **tela inicial do SimpleUI**, não à biblioteca. O Registro anota se a capa foi criada.
- **Galeria de figuras**: **Mais… › Ver as figuras** abre uma figura por página, em tela cheia. Cada uma só é baixada quando a página dela abre.
- **Jornal do dia e Atualizar com um toque**, direto na aba Notícias do painel.
- **Seleção de texto como no KOReader**: além de Copiar e Anotar trecho, **Traduzir** e (com um livro ou a biblioteca abertos) **Dicionário**. Com o Page Scrubber ativo, o toque longo continua com ele.
- **Janela aberta não fica por cima da tela de descanso** quando o Kindle bloqueia.
- **Ao acordar**, o Registro anota a memória livre. Isso ajuda a entender reinícios do Kindle durante o descanso: o Repouso não roda nada enquanto o Kindle dorme.

## 7.4.2
- **Jornal do dia só no Repouso**: não entra mais no histórico de leitura nem nas estatísticas do KOReader, e a tela inicial continua mostrando o livro de antes.
- **Capa do jornal**: nome, data, as três primeiras manchetes e quantas notícias. Aparece na tela de bloqueio quando o Kindle bloqueia com o jornal aberto (Almanaque, Capa, Leitura e outros modelos com a capa do livro).
- **Sem fantasma ao fechar o jornal**: a tela é redesenhada por inteiro.
- **Grafo**: os botões dizem o que mostram: **Só as diretas** (as notas ligadas à nota) ou **Ver 2 passos** (também as ligadas a essas).

## 7.4.1
- **Kindle reiniciando**: um parágrafo muito longo numa nota era medido inteiro, várias vezes, ao montar a página, e isso podia esgotar a memória do Kindle. Agora o texto é cortado em pedaços pequenos antes de medir.
- **Nota nova num passo só**: depois do título, a nota abre já em edição (antes abria só para ler).
- **Data das notas em dd-mm-aaaa**: a propriedade `criada` das notas novas sai como `16-12-2026`.
- **Figuras nas notícias**: agora também as imagens soltas no texto (sem `<figure>`) e as que vêm no próprio feed. Ícones, logotipos e imagens pequenas ficam de fora. Notícias já baixadas antes continuam sem figuras; as próximas trazem.
- **Lista de notícias em tela cheia**: cabem mais manchetes por página, então você vira menos páginas (e a tela do Kindle atualiza menos).

## 7.4.0
- **Notas Locais e Obsidian na mesma página**: no alto da aba Notas, **Locais** (só no Kindle, anotações rápidas, sem configurar nada) e **Obsidian** (o cofre: sincroniza, servidor, grafos). O toque troca.
- **Leitura em tela cheia** nas notas, como nas notícias; o toque no texto vira a página.
- **Selecionar texto** com toque longo, nas notícias e nas notas: **Copiar** ou **Anotar trecho em Trechos**.
- **Grafo em tela cheia e interativo**: o 2º toque põe a nota no meio, **‹ Anterior** volta; **Global** mostra as notas mais ligadas do cofre.
- **Figuras nas notícias**, sem cache: só o endereço fica guardado; a imagem vem para a memória quando você toca nela (com Wi-Fi) e sai ao fechar.
- **Toque num dia da semana** (aba Semana) abre os eventos e as tarefas do dia.
- **Clima sem repetição**: Leitura, Capa e Grifo mostram o clima numa linha junto da data; o bloco grande fica no Completo, no Agenda e no Almanaque.
- **Cofre no servidor**: voltar a uma pasta vista há pouco não usa a rede.

## 7.3.6
- **Mais… agora abre dentro da janela**: a lista de ações aparece no lugar do texto, com botões largos e **‹ Voltar** embaixo. Funciona nas notícias, nas notas grandes e em qualquer janela de várias páginas, e no e-ink é um redesenho a menos.
- **Notas grandes do servidor**: parágrafos longos passavam da altura da janela, que saía da tela e deixava os botões fora do lugar. Agora todo bloco cabe numa página.
- **"Não deu para abrir a nota: wantread"**: era o servidor demorando (nota grande ou Wi-Fi fraco). O Repouso tenta de novo com mais tempo; se ainda falhar e houver cópia no Kindle, abre a cópia.

## 7.3.5
- **Deslizar numa janela mudava a página do painel**: com qualquer janela do Repouso aberta, o painel por baixo agora ignora todos os gestos (deslizar, tocar, toque longo); só a janela responde.

## 7.3.4
- **Mais… não abria**: a lista de ações abria por baixo da janela (que fica sempre por cima) e não aparecia. Agora abre por cima, nas janelas da nota, do cofre e da notícia.

## 7.3.3
- **Ordem da lista da página Notas**: tocar no título NOTAS troca entre **recentes** e **por nome** (a mesma escolha do navegador do cofre).
- **Notas antigas no alto da lista**: a lista ficava guardada por até 2 minutos; agora a nota que você grava sobe na hora.

## 7.3.2
- **Toques e deslizes atravessavam as janelas**: com uma janela do Repouso aberta sobre a tela inicial do SimpleUI, um toque longo, um toque começado ou um deslize que a janela não usava ia para a tela de baixo (abria o livro ou virava a página lá). Agora a janela fica com todos os gestos.

## 7.3.1
- **Imagens do README e do manual** refeitas com a 7.3 (painel, tela de descanso, cofre, Ajustes e janelas).
- **Ajustes**: os grupos "MODO" e "MODO DE CADA HORÁRIO" agora dizem **MODELO**, como o resto.

## 7.3.0
O que você pediu: consertar o travamento ao excluir uma nota, revisar a função Notas, ver o grafo do Obsidian e uma revisão geral (técnica, visual e de uso) do Repouso, com atalhos e sem excesso.
- **Travamento ao excluir nota (corrigido)**: excluir uma nota com o cofre ligado a um servidor podia congelar a tela por minutos (a sincronização caía na tela, sem limite de tempo, e listava o servidor inteiro). Agora a exclusão é na hora, a sincronização automática sem processo separado fica para depois, a pedida tem limite de 45 s e cada pasta respeita o prazo. Também saíram da tela a gravação no Mindwtr, a verificação de atualização e os textos completos das notícias (vão para o processo separado).
- **Grafo da nota e etiquetas**: **Mais… › Grafo** desenha a nota e suas ligações (de ida e de volta), em uma ou duas voltas; toque para destacar, toque de novo para abrir. **Etiquetas**, na raiz do cofre, lista as `#etiquetas` e suas notas. Um índice das ligações guardado no Kindle se atualiza aos poucos, só com o que mudou, e nunca com a tela bloqueada ou um livro aberto.
- **Toques mais fáceis**: áreas de toque de pelo menos 52 px (abas, ×, linhas e botões); janelas com no máximo 4 ações à vista e o resto em **Mais…**; sem "Fechar" onde já existe ×.
- **Nomes mais claros**: **Modelo** do painel e da tela de descanso; **Grifo** (antes Calmo); **Muda com a hora** (antes Automático); **+ Nota** e **+ Tarefa**; **‹ Pasta acima**.
- **Ajustes no lugar**: a janela Ajustes troca o valor sem fechar e reabrir; ☐/☑ para ligar e desligar; o modelo vem de uma lista.
- **Área de leitura**: tocar no texto vira a página; o toque longo abre a edição (antes um toque abria o teclado sem querer). Listas que cortam mostram "mais N tarefas ›" ou "mais N compromissos ›".
- **Tela de descanso**: a hora do bloqueio num lugar só, sem o nome do modelo em cima, sem faixas pretas (menos fantasma no e-ink) e uma gravação a menos ao bloquear.
- **Menu**: o toque longo num item que zera um ajuste (pasta do cofre, sincronização, pasta das notícias) agora mostra a ajuda e pergunta antes. Avisos de erro sem texto técnico (os detalhes ficam no Registro do Repouso).
- **Documentação**: README mais curto, manual organizado por tarefa, créditos em `docs/creditos.md` e o histórico antigo em `docs/historico.md`.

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

---

As versões anteriores (7.0.5 e antes) estão em [docs/historico.md](docs/historico.md).
