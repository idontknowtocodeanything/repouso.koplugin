# Repouso — guia completo

> **Nome do plugin: `repouso.koplugin`.** Até a versão 1.x ele se chamava `dashboard.koplugin`. A loja de plugins identifica os plugins pelo nome da pasta e confundia o antigo com outro `dashboard.koplugin` (de outro autor), oferecendo uma "atualização" que substituiria este plugin pelo outro. Veja [Atualizando da versão `dashboard.koplugin`](#atualizando-da-versão-dashboardkoplugin).

Plugin para KOReader, pensado para o **Kindle Basic 3** (8ª geração, 600×800, 167 ppi).

## Dois usos

| | **Painel** | **Tela de descanso** |
|---|---|---|
| Quando | Você abre: **Repouso › Abrir o painel**, um gesto ou a ação rápida "Repouso" do SimpleUI | Sozinha, quando o Kindle bloqueia (no lugar da imagem do KOReader) |
| Aparelho | Acordado: o relógio anda, a tela atualiza a cada minuto | Dormindo: a tela fica parada, mostra a hora do bloqueio |
| Toques | Abrem agenda, clima, tarefas, mês, livros; "atualizado 21:10" no canto (ou toque longo) atualiza; toque longo no relógio troca o tema; **CONTINUAR ›** abre o último livro | O primeiro toque desbloqueia; se cair num item, ele abre em seguida |
| Fecha | Tocando fora das áreas ou abrindo um livro | Ao desbloquear |
| Seções | **Tela e aparência › Seções e widgets › O que aparece no painel** | **… › O que aparece na tela de descanso** |

O Repouso nunca abre sozinho com o Kindle acordado: o painel só aparece quando você pede. Para não usar a tela de descanso, desligue **Repouso › Usar como tela de descanso** (volta a imagem do KOReader).

**Onde fica cada ajuste (5.0).** No topo do menu do Repouso ficam só o essencial: Abrir o painel, Ver agora, Configuração guiada, Usar como tela de descanso, Economia de bateria, Modo viagem e Tema. **Agenda e tarefas**, **Clima**, **Livros e leitura**, **Notícias** e **Tela e aparência** ficam em **Repouso › Avançado**: os caminhos deste manual que começam por um desses nomes estão lá dentro.

O que ele mostra:

- **Relógio 24h** grande, com a data por extenso em português
- **Clima**: condição atual com ícone e previsão de até 7 dias numa janela própria (Open-Meteo, gratuito e sem chave de API; ou Pirate Weather, com chave gratuita)
- **Agenda**: próximos eventos de calendários `.ics` (arquivos locais e/ou URLs, como o endereço iCal secreto do Google Agenda)
- **Lendo agora**: o livro atual, com capa e barra de progresso
- **Próximas leituras**: sugestões com capa, baseadas no seu histórico
- **Estatísticas**: meta diária de leitura, dias seguidos e previsão de término do livro atual
- **Hoje em uma linha**: "3 eventos hoje · próximo 14:00 Reunião" logo abaixo da data
- **Tarefas do Mindwtr**: foco, prazos de hoje e próximas ações, da sincronização WebDAV; dá para marcar como feita, adiar para amanhã e criar uma tarefa rápida
- **Lembrete de evento**: uma faixa avisa "Em 10 min · Reunião" no painel
- **Trecho do dia**: um grifo seu, sorteado a cada dia entre os livros do histórico
- **Janelas de toque** no estilo do SimpleUI: toque no clima, na agenda ou num livro (também na tela de descanso, nos segundos depois de acordar; 6.1)
- **Projetos e lista do foco** (Mindwtr), **leitura da semana**, **feriados nacionais**, **modo foco de leitura** e **guarda-chuva no lembrete** (novidades da 3.0, veja [Novidades](../NOVIDADES.md))

**Primeiro uso:** **Repouso › Configuração guiada…** leva por cidade, calendários, tarefas do Mindwtr e fonte do clima, um passo de cada vez. O menu é organizado em grupos: **Agenda e tarefas**, **Clima**, **Livros e leitura**, **Tela e aparência** e **Atualização e ajuda**; no topo ficam os atalhos (painel, agenda, tarefas, previsão, notícias, leitura da semana, nota do livro).

![Prévia no Kindle Basic 3, tema claro](preview-kindle.png) ![Prévia no Kindle Basic 3, tema escuro](preview-kindle-escuro.png)

![Janela do clima](popup-clima.png) ![Janela da agenda](popup-agenda.png) ![Janela de tarefas](popup-tarefas.png) ![Detalhes de uma tarefa](popup-tarefa-detalhes.png) ![Projetos do Mindwtr](popup-projetos.png) ![Leitura da semana](popup-semana.png)

*Prévias geradas a partir do próprio código de layout do plugin (`repouso_view.lua`, `repouso_popup.lua`, `repouso_panels.lua`), com as fontes Noto Sans do KOReader numa tela de 600×800. As capas e os eventos são exemplos.*

## Instalação

### Pela loja de plugins (Storefront)

1. No KOReader, abra o **Storefront** e procure por **repouso**.
2. Instale `repouso.koplugin` e reinicie o KOReader.

O Storefront só oferece atualização quando existe uma *release* no GitHub com a tag da versão (`v2.2.0`, igual ao `_meta.lua`). Para não depender disso, o próprio plugin se atualiza (veja abaixo).

### Atualização pelo próprio plugin

- **Repouso › Atualização e ajuda › Atualizar plugin › Procurar atualização agora**: compara a versão instalada com a do repositório no GitHub. Se houver versão nova, o item vira **Instalar versão X agora**.
- Antes de atualizar, o aviso mostra as **novidades** de todas as versões depois da instalada (do arquivo `NOVIDADES.md`), inteiras e em páginas. As da versão instalada ficam em **Atualização e ajuda › Novidades desta versão**.
- **Aviso automático** (ligado por padrão; **Avisar quando houver nova versão**): uma vez por dia, se o Wi-Fi já estiver conectado, o plugin verifica (se falhar, tenta de novo em 2 horas) e mostra um aviso com os botões **Atualizar** e **Depois**. Cada versão é avisada uma vez só, e o menu continua mostrando "(X disponível)".
- A instalação baixa só os arquivos do plugin (sem testes nem prévias), todos do mesmo commit do GitHub (nunca uma mistura de versões, mesmo logo depois de uma versão nova), para uma pasta temporária e só substitui os instalados se tudo chegou inteiro. Se falhar, nada é alterado. Depois é preciso reiniciar o KOReader (o plugin oferece reiniciar na hora).
- **Ao abrir**: com internet, abrir a tela do Repouso (ou o KOReader) mostra o aviso de versão nova na hora, uma vez por sessão, mesmo que ela já tenha sido avisada antes. Com um livro aberto, o aviso espera você fechar o livro. Enquanto houver atualização, o painel mostra **"nova versão X"** em negrito no canto superior direito: toque para ver as novidades e instalar.
- Calendários, `calendarios.txt` e configurações ficam fora da pasta do plugin e não são tocados.

### Manualmente

1. Conecte o Kindle via USB.
2. Copie a pasta `repouso.koplugin` para `koreader/plugins/` (a pasta `tests/` é opcional e pode ser apagada).
3. (Opcional) Copie seus arquivos `.ics` e o `calendarios.txt` para `koreader/repouso/`. A pasta é criada sozinha na primeira execução.
4. Reinicie o KOReader. O menu fica em **Ferramentas › Repouso (dashboard)** (com o SimpleUI, no menu onde ele agrupa os plugins).

### Atualizando da versão `dashboard.koplugin`

1. **Não use "Atualizar" na loja de plugins** para o antigo `dashboard.koplugin`: isso instala o plugin de outro autor.
2. Apague a pasta `koreader/plugins/dashboard.koplugin` e copie a nova `repouso.koplugin`.
3. A partir da versão 4.0 o plugin não copia mais as configurações e os calendários da pasta antiga: copie à mão `calendarios.txt` e os `.ics` de `koreader/dashboard/` para `koreader/repouso/` (ou instale a 3.10.1 primeiro, que copia sozinha).
4. Gestos que usavam "Dashboard: tela de descanso" precisam ser configurados de novo com **"Repouso: painel"**.

Os módulos internos também têm o prefixo `repouso_` (`repouso_weather.lua` etc.), para não colidir com módulos de mesmo nome de outros plugins.

## Calendários

Há duas formas, que podem ser combinadas:

| Fonte | Como |
|---|---|
| Arquivos locais | Copie `*.ics` para `koreader/repouso/` |
| URLs | **Repouso › Avançado › Agenda e tarefas › Calendário › Adicionar URL…** (`https://`, `http://` ou `webcal://`) |
| CalDAV com senha | A mesma janela ou o `calendarios.txt`, com `caldav ` antes do endereço (veja abaixo) |

- **Arquivo `calendarios.txt`**: crie `koreader/repouso/calendarios.txt` com uma URL por linha. É o jeito mais fácil de colocar URLs longas sem digitar no Kindle. Veja `exemplo/calendarios.txt`.

**Etiquetas**: com mais de um calendário, cada evento mostra discretamente de qual calendário veio. O nome vem, nesta ordem:
1. de um comentário curto logo acima da URL (`# Trabalho`) ou da forma `Trabalho | https://…`;
2. do nome do próprio calendário (`X-WR-CALNAME`);
3. do nome do arquivo `.ics`.

A URL nunca aparece na tela nem nas mensagens de erro: só a etiqueta ou o domínio.

**Visão da semana**: no painel, toque na agenda para ver os próximos 14 dias. Tocar num evento da tela abre direto os detalhes dele.

### CalDAV com usuário e senha (Nextcloud, Fastmail, iCloud…)

1. Cadastre o servidor em **Ferramentas › Armazenamento em nuvem** do KOReader como WebDAV, com o endereço, o usuário e a senha (de preferência uma senha de aplicativo).
2. Adicione o calendário com `caldav ` antes do endereço da coleção, no menu ou no `calendarios.txt`:
   `caldav https://nuvem.exemplo.com/remote.php/dav/calendars/ana/pessoal/` (com etiqueta: `Pessoal | caldav https://…`).

O plugin acha o servidor pelo endereço (o mesmo domínio; entre vários, o mais parecido) e lê usuário e senha de lá na hora; o Repouso não guarda cópia da senha. Ele pede ao servidor só os eventos das últimas 2 semanas ao próximo ano (`REPORT` do CalDAV); se o servidor não aceitar, baixa o calendário inteiro. Sem servidor cadastrado, a atualização diz o que falta. Esta função foi testada com respostas simuladas de servidores CalDAV, não com cada serviço: se o seu não funcionar, mande o relatório (Atualização e ajuda › Salvar relatório).

### Google Agenda (não precisa de chave de API)

O Google não usa chave de API aqui: ele fornece uma **URL secreta**, que já contém o token de acesso.

1. No computador, abra calendar.google.com › ⚙ **Configurações**.
2. À esquerda, em *Configurações das minhas agendas*, clique na sua agenda › **Integrar agenda**.
3. Copie o **Endereço secreto no formato iCal** (termina em `/basic.ics`).
4. Conecte o Kindle via USB e crie `koreader/repouso/calendarios.txt` com essa URL numa linha.
5. No Kindle: **Repouso › Avançado › Agenda e tarefas › Calendário › Atualizar agora**.

Repita os passos 2 a 4 para cada agenda (uma URL por linha). **Trate essa URL como uma senha**: quem tiver a URL vê sua agenda. Não a coloque em repositórios. Se ela vazar, use **Redefinir** na mesma tela do Google para gerar outra.
- As URLs são baixadas para `koreader/repouso/.cache/`, então a agenda continua aparecendo offline.
- **Atualização automática** (padrão: a cada 6 h): só acontece quando o Wi-Fi **já está** conectado, ao acordar o aparelho ou ao conectar. Não liga o Wi-Fi sozinha, para poupar bateria.
- **Atualizar agora** (ou toque longo no painel) liga o Wi-Fi se for preciso.

O que o leitor de `.ics` entende:
- eventos de dia inteiro e com horário, `DURATION`, eventos cancelados;
- **fusos horários**: UTC, `TZID` com as definições `VTIMEZONE` do próprio arquivo (inclusive horário de verão), e uma tabela embutida para quando o arquivo não traz a definição (fusos do Brasil, UTC, principais da Europa e dos EUA);
- **repetições** (`RRULE`): diária, semanal, mensal e anual, com `INTERVAL`, `COUNT`, `UNTIL`, `WKST`, `BYDAY` com ordinal ("2ª terça", "última sexta"), `BYMONTHDAY` (inclusive "último dia do mês"), `BYMONTH`, `BYYEARDAY` e `BYSETPOS` ("último dia útil");
- `RDATE`, `EXDATE` e ocorrências alteradas (`RECURRENCE-ID`).

## Clima

1. **Repouso › Avançado › Clima › Cidade** → digite o nome (ex.: "São Paulo") → escolha na lista. Ou use **Coordenadas manuais…** (ex.: `-23.5505, -46.6333`).
2. O plugin baixa a previsão na hora. Depois, **a cada 2 h** (configurável), ao acordar o aparelho ou conectar o Wi-Fi, desde que o Wi-Fi já esteja ligado.
3. A previsão fica em `koreader/repouso/.cache/weather.json`, então a tela de descanso mostra o último dado mesmo offline. O canto direito indica quando foi a última atualização ("atualizado 21:10" ou, se for de outro dia, "10-12-2026 21:10").

Com o clima ligado, o relógio vai para a esquerda e o clima para a direita, separados por um filete. O painel mostra, no alto, o ícone e a temperatura atual com a **máxima** e a **mínima** de hoje à direita; embaixo, a condição em negrito, a chuva (**"chuva às 15h (70%)"** quando há chuva provável nas próximas 12 h; senão a chance e os milímetros do dia) e umidade, sensação térmica; e, sob um filete, colunas com os próximos dias (dia, ícone, a máxima em negrito e a mínima ao lado, e a chance de chuva com uma gota). As colunas que não couberem são omitidas.

**Gráfico das próximas 12 horas** (**Clima › Gráfico das próximas 12 horas**, ligado de início): no bloco do clima do painel e da tela de descanso, um ponto por hora na altura da temperatura e, embaixo, barras da chance de chuva, com a mínima e a máxima do período e a maior chance de chuva no alto. A cada 3 horas, a temperatura aparece em negrito sobre a hora (6.0.3). Ele fica no lugar das colunas dos próximos dias; sem a previsão por hora (fonte que não traz as horas), as colunas voltam.

**Previsão completa**: toque no painel do clima (ou **Repouso › Ver agora › Ver previsão do tempo**, ou **Clima › Ver previsão do tempo**). Abre uma janela com:
- o tempo agora: ícone grande, temperatura atual, condição, mínima, máxima, chance e milímetros de chuva do dia, a hora da próxima chuva provável, sensação térmica, umidade e vento;
- os próximos 7 dias, um por linha: dia, ícone, condição, chance de chuva (com o ícone de gota), **máxima** e mínima;
- as **próximas horas**: de 2 em 2 horas nas próximas 12, com ícone, temperatura e chance de chuva;
- o horário do nascer e do pôr do sol ("sol 06:12 às 18:40");
- o botão **Atualizar** baixa a previsão de novo (com Wi-Fi). Com o clima desligado, o relógio fica centralizado. Dados de [Open-Meteo](https://open-meteo.com) (CC BY 4.0). Para não usar o clima, desmarque **Clima** nas duas listas de **Seções e widgets** (6.3).

**Aviso de calor e frio** (**Clima › Aviso de calor e frio**): quando a máxima de hoje chega ao limite de calor (padrão 35°) ou a mínima fica no limite de frio (padrão 8°; de manhã olha hoje, à tarde e à noite olha amanhã cedo), a linha "sensação · umidade" do painel vira um aviso em negrito, como "Calor forte hoje: até 36°" ou "Frio amanhã cedo: 6°". Sem aviso de temperatura, aparece "UV muito alto hoje (9)" quando o índice UV do dia é 8 ou mais. A janela do clima mostra o aviso e o índice UV de hoje ao lado do nascer e do pôr do sol.

**Pirate Weather (opcional).** Em **Clima › Fonte** escolha entre **Automática** (padrão: Pirate Weather se houver chave, senão Open-Meteo), **Open-Meteo** ou **Pirate Weather**. A chave gratuita, criada em [pirateweather.net](https://pirateweather.net), é digitada em **Clima › Fonte › Chave do Pirate Weather…** (o campo esconde o texto e a chave salva nunca é mostrada) ou fica na primeira linha de `koreader/repouso/pirateweather.txt` (linhas com `#` são ignoradas). Se o Pirate Weather falhar (chave recusada, limite de consultas, servidor fora do ar), o plugin baixa do Open-Meteo na mesma hora e avisa. A chave não entra no registro, nos avisos nem no relatório. A janela do clima diz "Pirate Weather" quando os dados vieram dele.

## Lendo agora

Fica à esquerda das sugestões, separado por um filete, e mostra capa, título, autor e a porcentagem lida com uma barra de progresso.

- Com um livro aberto, mostra esse livro e a página atual. Com **páginas de referência** ligadas no livro (menu do KOReader, as páginas do livro impresso), o "p. 153 de 320" usa esse número lógico, como o SimpleUI (6.0.2); a porcentagem, o tempo que falta e o capítulo continuam pelas páginas da tela, que são as que o plugin Estatísticas conta.
- **Capítulo e tempo no livro** (6.0.2, modelo Leitura da tela de descanso): no espaço ao lado da capa, embaixo do tempo que falta, o capítulo atual ("CAPÍTULO 7 · faltam 12 páginas", ou o título do capítulo quando ele tem nome) e quanto você já leu desse livro ("5 h 20 lidos · em 9 dias"). O capítulo vem do sumário que o KOReader já montou (nunca é montado na hora de bloquear); cada bloco só aparece se couber ao lado da capa.
- Na biblioteca, mostra o livro mais recente do histórico que ainda está em leitura (os terminados são ignorados).
- O livro atual nunca aparece nas sugestões. As sugestões que não couberem ao lado dele são omitidas.
- Com o plugin Estatísticas do KOReader ativo, mostra também o **tempo estimado para terminar** ("faltam ~2 h 10"), calculado pelo seu ritmo médio nesse livro. Desde a 6.0.2 a conta é a mesma do SimpleUI: média por página com o limite de tempo por página do plugin Estatísticas (padrão 120 s), vezes as páginas do livro, vezes a parte que falta (a mesma porcentagem do rodapé do KOReader).
- Toque no livro (no painel ou na tela de descanso) para abri-lo. O mesmo vale para as capas das próximas leituras.
- **Toque longo num livro** (no painel) abre os detalhes: título, autor, porcentagem lida, situação e seu último grifo nele, com os botões **Abrir**, **Hoje não** (some das sugestões até amanhã) e **Nunca** (não sugere mais). Para desfazer: **Livros e leitura › Próximas leituras › Voltar a sugerir os livros marcados "Nunca"**.
- **Nota do livro** (4.5.0, com o plugin **Tomedown**): o Tomedown grava os grifos de cada livro como uma nota em Markdown (`Autor - Título.md`, em `koreader/clipboard/tomedown/` ou na pasta escolhida nele). O Repouso lê essa nota, sem alterar nada e sem internet, e mostra numa janela com páginas: a situação e o número de grifos, o seu texto de **Minhas notas** (acima da parte gerada pelo Tomedown) e os grifos por capítulo, com página, ★ nos especiais e a sua anotação embaixo. Abre pelo botão **Nota** nos detalhes do livro (toque longo) ou em **Ver agora › Nota do livro atual**. A nota é achada pelo registro do próprio Tomedown e, se faltar, pelo título e autor no cabeçalho de cada nota. Se o livro ainda não foi exportado, o aviso diz isso. Com **Keep my notes** e **Bring in edits made in Obsidian** ligados no Tomedown, o que você escreve no Obsidian chega ao Kindle a cada exportação, e aparece aqui.
- Para desligar: **Livros e leitura › Próximas leituras › Mostrar livro atual**.

## Estatísticas e trecho do dia

Tudo em **Repouso › Avançado › Tela e aparência › Seções e widgets**.

- **Estatísticas de leitura**: a barra superior mostra o tempo lido hoje e quantos dias seguidos você leu ("lido hoje 42 min · 6 dias seguidos"). Os dados vêm do banco do plugin Estatísticas do KOReader (`settings/statistics.sqlite3`). Sem o plugin, nada aparece. Toque nesse trecho para abrir a Leitura da semana; toque em "Bateria x%" para abrir a janela da bateria (6.0.2).
- **Contagem igual à do SimpleUI** (6.0.2): o tempo do dia é a soma do tempo de cada página naquele dia; as páginas de hoje são as páginas diferentes com tempo de leitura; a média diária é a dos últimos 7 dias; um dia só conta na sequência se teve tempo de leitura; a maior sequência olha todo o histórico. **Dias congelados** do SimpleUI (quando a sequência dele não está no modo "real") também contam na sequência do Repouso e aparecem como um ponto vazado no cartão e na janela Sequência. O Repouso só lê esses dias, nunca muda nada no SimpleUI.
- **Cartões de leitura** (só no painel; **Seções e widgets › O que aparece no painel › Cartões de leitura**, ligado de início; na 6.6.5, em barras da semana, a não ser que você escolha **Sua leitura no painel: Cartões**): três cartões sob o relógio. **Hoje** mostra o tempo lido e as páginas lidas hoje (sem páginas, a meta diária); **Média diária**, a média dos últimos 7 dias, hoje incluído, com os 7 dias em barrinhas (6.0.1; a mais alta é o dia em que mais leu); **Sequência**, os dias seguidos e um ponto por dia da semana (cheio = dia com leitura, o último é hoje). Cada cartão abre a sua janela: **Hoje** abre *Leitura de hoje* (tempo, páginas, meta, primeira e última leitura e os livros do dia); **Média diária** abre *Leitura da semana*; **Sequência** abre *Sequência* (a atual, a maior e as últimas 5 semanas em pontos). Com o **Reading Insights** instalado, abrem a visão geral, o mapa de leitura e a sequência dele (veja abaixo).
- **Meta diária de leitura** (desligada, 15, 30, 45 ou 60 min; padrão 30): troca o "lido hoje" por quanto falta, "faltam 12 min para a meta", e, depois, "meta de 30 min cumprida". O mesmo aparece no cartão **Hoje** ("faltam 12 min"), inclusive no modo foco de leitura.
- **Previsão de término do livro**: junto do tempo restante, quantos dias faltam no seu ritmo ("faltam ~12 h · ~64 dias no seu ritmo"; onde não cabe, "~12 h · ~64 dias"). São duas contas:
  - **~12 h** é o tempo de leitura que falta neste livro: a sua média por página nele (contada como no SimpleUI) vezes as páginas que faltam;
  - **~64 dias** é esse tempo dividido pela sua média de leitura por dia nas últimas 2 semanas, somando todos os livros (12 h ÷ 11 min por dia ≈ 64 dias). Lendo mais por dia, o número cai. Só aparece com 5 min ou mais por dia, em média.
  O toque longo no livro em leitura (no painel) abre os detalhes com a conta por extenso, em **Para terminar** (6.0.3).
- **Bateria**: na tomada, a barra superior mostra "Carregando 19%" por extenso; se faltar espaço, a sequência de dias sai antes. **Bateria fraca**: abaixo de 15% e fora da tomada, ela pede " · carregue" em negrito; abaixo de 10%, a tela de descanso mostra uma faixa preta "Bateria 8% · carregue o Kindle" no alto.
- **Trecho do dia**: um grifo seu, sorteado uma vez por dia entre os livros do histórico. Aparece no espaço que sobra. Nunca tira lugar da agenda: aparece quando a agenda está curta ou desligada.
- **Seções**: a agenda e os livros podem ser desligados, e a ordem pode ser invertida (livros em cima).

**Fluidez.** O relógio do painel é redesenhado a cada minuto sem refazer contas: as repetições dos calendários são expandidas uma vez por dia (ou quando um arquivo muda) e as estatísticas são lidas no máximo a cada 2 minutos. Downloads e o cálculo das sugestões esperam enquanto você interage: logo depois de acordar o aparelho ou ao abrir um livro, eles ficam para depois. Tocar num livro abre o livro direto, sem redesenhar a biblioteca antes.

O cálculo das sugestões e do trecho do dia leva alguns segundos num Kindle. Por isso ele é feito logo depois de abrir o KOReader, acordar o aparelho ou fechar um livro. Na hora de bloquear, a tela de descanso só lê o que já está pronto.

## Sugestões de livros

### Lista "Quero ler" do SimpleUI

A primeira fonte das próximas leituras é a sua lista **"Quero ler" / To Be Read**, na ordem da própria lista. O plugin procura:

1. a coleção escolhida em **Livros e leitura › Próximas leituras › Fonte das próximas leituras › Escolher coleção…**;
2. a lista guardada nas configurações do SimpleUI (`settings.reader.lua`, chaves `simpleui…`, ou `settings/simpleui*.lua`, sob chaves como `tbr`, `to_be_read`, `quero_ler`);
3. uma coleção do KOReader chamada "Quero ler", "To Be Read", "TBR", "Para ler", "A ler" ou "Want to read".

Livros terminados ou abandonados saem da lista automaticamente. Em **Fonte das próximas leituras** você escolhe entre:
- **Lista "Quero ler" + sugestões** (padrão): a lista primeiro, depois as sugestões automáticas para completar.
- **Só a lista "Quero ler"**.
- **Só sugestões automáticas**.

O item **Lista: …** do mesmo menu mostra qual lista foi encontrada e os primeiros livros. Se aparecer "não encontrada", escolha a coleção usada pelo SimpleUI em **Escolher coleção…**.

### Sugestões automáticas

As sugestões são livros **nunca abertos** da pasta de livros (por padrão, a pasta inicial do KOReader), nesta ordem:

1. **Próximo volume de uma série** que você leu, a série lida mais recentemente primeiro (ex.: "Próximo da série: 3 de 5 · Saga")
   - **Chegou do Calibre**: o livro mais novo que o Calibre enviou sem fio nos últimos 7 dias (com dois ou mais: "Chegaram 3 do Calibre"). Usa a pasta de entrada configurada no plugin Calibre do KOReader.
2. **Mesmo autor** de um livro lido recentemente
3. **Da sua coleção**: livros nas coleções/favoritos
4. **Novo na biblioteca**: o arquivo adicionado mais recentemente
5. **Escolha do dia**: um sorteio que fica igual durante o dia todo

O livro que você está lendo mostra a posição na série ("3 de 5 · Saga", ou "nº 3 · Saga" quando o total não é conhecido). O total é o maior número da série encontrado na biblioteca ou no histórico.

Título, autor, série e capa vêm do cache do **Navegador de capas** (coverbrowser), o mesmo que o SimpleUI usa. Se um livro ainda não estiver no cache, aparece um cartão com o título e o autor no lugar da capa. Abra a pasta uma vez no modo mosaico para indexar os livros. O livro aberto no momento nunca é sugerido. As sugestões são recalculadas ao fechar ou terminar um livro, ou a cada 6 h.

## Agenda: hoje e lembretes

**Detalhes de um item**: na janela da agenda, toque num evento para ver o título completo, o dia e o horário (início e fim), o local, o calendário e a descrição. A descrição vem sem HTML, sem links (eles não abrem no Kindle) e sem o bloco de convite do Google Meet, Zoom ou Teams. Uma tarefa do Mindwtr na agenda abre direto os detalhes da tarefa. **‹ Agenda** volta para a mesma página da agenda.

**Feriados** (ligado por padrão; **Agenda e tarefas › Feriados**): os feriados do Brasil entram na agenda com a etiqueta **Feriado**, calculados no próprio Kindle, sem rede: Confraternização Universal, Carnaval, Sexta-feira Santa, Tiradentes, Dia do Trabalho, Corpus Christi, Independência, Nossa Senhora Aparecida, Finados, Proclamação da República, Consciência Negra e Natal. Se um calendário seu já traz o feriado (mesmo dia e nome parecido), ele não aparece duas vezes. Feriados não contam no "N eventos hoje".
- **Estado**: escolha a sigla para somar os feriados estaduais de data fixa (ex.: SP 9 de julho, RJ São Jorge, RS Revolução Farroupilha). A lista é de melhor esforço e deixa de fora estados com feriado móvel ou incerto: confira com o calendário oficial e complete com o arquivo abaixo.
- **Arquivo `feriados.txt`**: crie `koreader/repouso/feriados.txt` com uma data por linha: `23/03 Aniversário da cidade` (todo ano) ou `15/08/2027 Ponte` (só naquele ano). Linhas com `#` são ignoradas. Veja `exemplo/feriados.txt`.

**Calendários na tela** (**Agenda e tarefas › Calendários na tela**): para cada calendário já visto, escolha **Sempre mostrar**, **Esconder no fim de semana** (bom para o calendário do trabalho) ou **Nunca mostrar na tela**. Vale só para o painel e a tela de descanso: a janela **Ver agenda** continua mostrando tudo.

**Dias livres**: na janela da agenda, os dias sem nada nos próximos 7 dias aparecem discretos ("Quarta 16-12 · sem eventos"), para ver de relance quando a semana está livre.

**Guarda-chuva no lembrete** (**Agenda e tarefas › Guarda-chuva no lembrete**): se o evento do lembrete tem local e a previsão em cache indica chuva (chance de 50% ou mais) até o fim dele, o lembrete termina com "· leve guarda-chuva".

Em **Repouso › Avançado › Agenda e tarefas › Calendário**:

- **Resumo de hoje sob a data**: uma linha sob a data por extenso, como "3 eventos hoje · próximo 14:00 Reunião", "agora: Aula (termina em 20 min)" (ou "(até 15:30)" quando falta mais de uma hora) ou "1 evento hoje (dia todo)". Some quando não há nada no dia.
- **Lembrete antes do evento** (desligado, 5, 15, 30 ou 60 min; padrão 15): no painel, uma faixa preta no topo avisa "Em 10 min · Reunião · Sala 2". Toque nela para abrir a agenda.
- **Tela de descanso: só a agenda de hoje**: a tela de descanso mostra só os eventos de hoje, em letra maior.

## Tarefas do Mindwtr

O [Mindwtr](https://github.com/dongdongbh/Mindwtr) é um app de tarefas no estilo GTD. Se você sincroniza o Mindwtr por **WebDAV**, o Repouso lê as mesmas tarefas.

**O que o Kindle muda no Mindwtr.** Só três coisas: **Feita ✓** e **Amanhã** nos detalhes de uma tarefa (com confirmação), e **+ Nova** (a tarefa vai para a Caixa de entrada). A gravação troca só a tarefa certa e deixa o resto do arquivo igual; se o Mindwtr gravou no meio do caminho, o Repouso relê e tenta de novo uma vez.

**Sem Wi-Fi (5.2).** Uma tarefa nova sem Wi-Fi vai direto para a fila, sem perguntar (6.0.2), e já aparece na Caixa de entrada com "esperando o Wi-Fi". Com o Wi-Fi desligado, Feita ✓ e Amanhã perguntam: **Enviar depois** põe a mudança numa fila, que vai para o Mindwtr sozinha quando o Wi-Fi conectar (ou na próxima atualização das tarefas), na ordem dos toques; **Ligar Wi-Fi** grava na hora. A janela Tarefas mostra quantas mudanças estão esperando. "Amanhã" conta a partir do dia do toque (se o envio atrasar tanto que esse dia passou, a tarefa fica para hoje). Mudanças que não fazem mais sentido (tarefa apagada ou já feita em outro aparelho) saem da fila e ficam no registro.

**Com o servidor do KOReader (recomendado).** Se o mesmo WebDAV já está em **Ferramentas › Armazenamento em nuvem**:

1. **Repouso › Avançado › Agenda e tarefas › Tarefas (Mindwtr) › Servidor do KOReader…** e escolha o servidor.
2. Navegue até a pasta do Mindwtr. A pasta certa mostra "data.json do Mindwtr encontrado aqui" e o botão **✓ Usar esta pasta**. Se a listagem não funcionar no seu servidor, use **Digitar caminho…**.
3. **Atualizar tarefas agora** (ou toque longo no painel). Depois, as tarefas são atualizadas junto com os calendários.

O Repouso guarda só o nome e o endereço do servidor e a pasta. Usuário e senha continuam só no Armazenamento em nuvem e são lidos na hora de baixar: trocar a senha lá vale também aqui. Se o servidor for apagado ou mudar de endereço, o diagnóstico avisa.

**À mão.** Em **Configurar à mão**: **Pasta WebDAV…** (a mesma pasta configurada na sincronização do Mindwtr; o plugin lê `<pasta>/data.json`, e um endereço terminado em `.json` também serve), **Usuário…** e **Senha…** (use uma senha de aplicativo se o servidor oferecer; ela fica gravada em `koreader/settings/repouso.lua`). Só vale quando nenhum servidor do KOReader está escolhido.

**Janela "Tarefas"**: botão **Tarefas** na janela da agenda, **Repouso › Avançado › Agenda e tarefas › Tarefas (Mindwtr) › Ver tarefas**, a ação rápida **Tarefas** do SimpleUI ou um gesto. Ela mostra:
- **Foco**: as tarefas com estrela no Mindwtr;
- **Para hoje**: as que vencem hoje (com a hora, se houver) e as **atrasadas**, em negrito;
- **Caixa de entrada** (6.0.2): as tarefas que acabaram de chegar ao Mindwtr, inclusive as criadas no Kindle, a mais nova primeiro;
- **Próximas ações**: as tarefas com situação "próxima";
- **Próximos prazos**, **Aguardando** e **Algum dia** (6.0.2): as demais tarefas ativas. Uma tarefa nunca aparece em duas listas; uma da Caixa de entrada com prazo depois de hoje fica em Próximos prazos.

**Nova tarefa em um toque** (6.0.2): a ação rápida **Nova tarefa** do SimpleUI, o gesto `Repouso: nova tarefa no Mindwtr` e a linha **+ Nova tarefa** no alto da página Tarefas do painel abrem direto o teclado. Escreva e toque em **Adicionar**: com Wi-Fi a tarefa é gravada na hora; sem Wi-Fi, fica na fila. A janela Tarefas também tem o botão **+ Nova**.

**Detalhes**: toque numa tarefa para abrir a descrição, a lista de itens (feitos e pendentes), prazo, início, projeto, contextos, etiquetas, local, prioridade, energia, tempo estimado, responsável e repetição. **‹ Tarefas** volta para a lista. Os detalhes ficam num arquivo à parte (`.cache/mindwtr-detalhes.txt`), lido só ao tocar: a tela de descanso continua leve.

Tarefas com data de início no futuro só aparecem quando a data chega, como no Mindwtr. Sob a data aparece a linha **"2 tarefas para hoje ›"** (com "· 1 atrasada" e o rótulo em negrito quando há atrasadas): tocar nela abre a janela de tarefas (o resumo dos eventos, logo acima, continua abrindo a agenda). Desligue em **Mostrar no resumo de hoje**.

**Lista da tarefa em foco**: sob "N tarefas para hoje ›", uma linha com os itens que faltam da lista (checklist): "Lista 2 de 5: Leite · Pão · Café". Entre as tarefas em foco, só contam as que têm itens pendentes; vale a de prazo mais próximo, depois a de prioridade maior no Mindwtr (urgente, alta, média, baixa), depois a ordem do Mindwtr. Sem lista nas tarefas em foco, vale a de uma tarefa para hoje. Com mais de uma lista, a linha mostra o nome da tarefa e quantas outras há: "Mercado 1/3 (+1 lista): Leite · Pão". Some quando as listas estão completas. O toque abre a própria tarefa, com todos os itens da lista. Desligue em **Lista da tarefa em foco na tela**.

**Projetos**: botão **Projetos** na janela de tarefas (ou **Tarefas (Mindwtr) › Ver projetos**). Cada projeto ativo aparece com "4 de 9 feitas" e uma barra de progresso os contextos das tarefas abertas ("@casa 2 · @mercado 1"; o total de todos os projetos fica no alto) e, se tiver prazo no Mindwtr, "Prazo 20-12 · faltam 8 dias" (em negrito quando vence hoje ou está atrasado); toque num projeto para ver o que falta nele e, depois, os detalhes de cada tarefa. A contagem é feita no download (`.cache/mindwtr-projetos.txt`).

**Tarefas na agenda**: as tarefas com prazo hoje ou nos próximos dias também entram na agenda (na tela e na janela), com a etiqueta **Tarefa**: as sem hora como "Dia todo", as com hora no horário. As atrasadas ficam só na janela de tarefas, e as tarefas não contam no "3 eventos hoje". **A tarefa do Mindwtr tem prioridade**: quando o Mindwtr sincroniza as tarefas com o Google Agenda, a cópia que chega pelo calendário (mesmo dia e mesmo título, sem diferenciar maiúsculas, acentos e símbolos como ☐) sai da agenda e do "N eventos hoje", e fica só a tarefa. Com **Tarefas com prazo na agenda** desligado, o calendário fica como está. Desligue em **Tarefas com prazo na agenda**. A contagem é refeita a cada vez que a tela é montada (a cada minuto no painel e ao acordar), sem rede.

- **Criptografia**: com a criptografia da sincronização ligada no Mindwtr, o arquivo vira `data.enc.json` e o Kindle não consegue ler. O plugin avisa; para usar, desligue a criptografia da sincronização.
- O download reduz o arquivo a uma lista pequena (`.cache/mindwtr.txt`). A tela de descanso só lê essa lista, sem rede e sem processar JSON na hora de bloquear.

## Notícias (RSS)

**Ver agora › Notícias** (4.6.0; 6.4: contagem das novas e o botão **Lidas ✓**) mostra as manchetes dos grupos de feeds que você escolher, das mais novas para as mais antigas, separadas por dia ("HOJE", "ONTEM"), com o nome do feed e a hora. Tocar numa manchete abre a notícia com o texto completo (4.6.1): o que o feed traz, quando já é o texto todo, ou a página da notícia baixada naquela hora, sem menus e rodapés (com o Wi-Fi ligado). O texto fica guardado para ler sem internet. Sem Wi-Fi aparece o resumo, com o botão **Texto completo**, que liga o Wi-Fi e carrega.

- **De onde vêm os feeds**: da lista do plugin **RSS Reader** (os feeds locais dele, em `rssreader_local_defaults.lua`), com os mesmos grupos. Assim não há duas listas para manter. Sem o RSS Reader, de `koreader/repouso/feeds.txt` (modelo em `exemplo/feeds.txt`: `# Grupo` e, em cada linha, `Título | URL` ou só a URL).
- **Grupos**: o botão **Grupos** na janela liga e desliga cada grupo (✓). Só os grupos marcados são baixados e aparecem; sem nenhum marcado, nada é baixado.
- **Quando baixa**: no **Atualizar** da janela (liga o Wi-Fi se preciso) e no toque longo do painel; sozinho, só com o Wi-Fi já ligado e no máximo a cada 3 horas, um feed por vez e esperando você parar de mexer, para a tela não travar. O modo viagem desliga o automático. Cada feed tem até 20 segundos; um feed fora do ar mantém as manchetes da vez anterior.
- **Sem internet**: guarda até 6 manchetes por feed (150 no total) em `repouso/.cache/news.txt`, e a janela mostra o que já foi baixado.
- **Ler artigo**: com o RSS Reader instalado, o botão abre a notícia inteira no KOReader pelo próprio RSS Reader (que baixa a página, limpa e abre; precisa de Wi-Fi).
- Também abre pelas **Ações rápidas do SimpleUI** (Notícias) e pelo gesto **Repouso: notícias (RSS)**.


**Salvar para ler depois (5.1).** Na janela da notícia, **Salvar** grava a notícia como uma nota em Markdown (`AAAA-MM-DD Título.md`), com as propriedades `title`, `source`, `url`, `published`, `saved` e `tags: noticia`, que o Obsidian mostra como propriedades da nota. Escolha a pasta em **Avançado › Notícias › Pasta das notícias salvas** (toque longo volta ao padrão, `koreader/repouso/salvas`). Para levar ao Obsidian, use uma pasta do cofre sincronizada com o Kindle (Syncthing, por exemplo) ou copie a pasta pelo cabo. **Salvas**, na janela das Notícias, lista as notas e abre cada uma para ler sem internet; **Apagar** remove a nota (com confirmação). Uma nota apagada ou movida por fora some da lista sozinha.

**Obsidian (6.5).** Parágrafos que começam com `#`, `>`, `-` ou `1.`, e trechos com `[[` ou `%%`, são escapados para continuarem texto no Obsidian. Veja também "Dos seus plugins e ações rápidas (6.5)".

**Comentário (5.3).** Ao tocar em **Salvar**, uma janela pede um comentário opcional. Ele vai no topo da nota, num destaque do Obsidian (`> [!note] Meu comentário`), e aparece no começo ao reler a nota no Kindle. **Sem comentário** salva direto; para nunca perguntar, desligue **Avançado › Notícias › Pedir um comentário ao salvar**.

## Leitura da semana e modo foco

**Leitura da semana**: toque nas estatísticas no alto da tela ("faltam 12 min para a meta · 6 dias seguidos") ou use **Repouso › Ver agora › Leitura da semana**. A janela mostra, em números grandes, o total da semana, a média por dia e em quantos dias a meta foi cumprida (sem meta, o melhor dia); embaixo, os últimos 7 dias nas mesmas barras verticais do modelo Leitura (6.0.1: os minutos em cima, a meta tracejada, hoje em negrito) e os **livros terminados no mês** (os marcados como terminados no KOReader). Usa o banco do plugin Estatísticas do KOReader.

**Modo foco de leitura** (**Livros e leitura › Modo foco de leitura**): no horário escolhido (por exemplo, das 20 h às 23 h), a tela mostra só o relógio, o clima e os livros, sem agenda e sem tarefas, e o alto da tela diz "Hora de ler". Início e fim na mesma hora não têm efeito (o menu avisa).

## Formato de data

Datas numéricas aparecem sempre como **DD-MM-AAAA** (ex.: `03-01-2027`): na janela da agenda, na hora da última atualização do clima, no diagnóstico e no menu de atualização.

## Modo escuro

Em **Repouso › Tema** (6.6: saiu de Aparência; o **Horário escuro** fica no mesmo submenu):

| Tema | Comportamento |
|---|---|
| **Seguir o modo noturno** (padrão) | Claro normalmente, escuro quando o modo noturno do KOReader está ligado (o mesmo que o SimpleUI usa) |
| **Sempre claro** | Claro mesmo com o modo noturno ligado |
| **Sempre escuro** | Escuro mesmo com o modo noturno desligado (bom para a tela de descanso à noite) |
| **Escuro do pôr ao nascer do sol** | Usa o nascer e o pôr do sol da previsão do tempo da sua cidade (sem previsão, escurece das 18h às 6h) |
| **Escuro em horário fixo** | Escuro entre as horas escolhidas em **Horário escuro** (padrão 21 h às 7 h) |

No escuro, os três níveis de cinza são espelhados (mesmo contraste sobre fundo preto) e as capas mantêm as cores originais, sem inverter. Textos de várias linhas e os botões das janelas também seguem o fundo escuro (até a 2.5.1 eles apareciam como blocos brancos).

## Modos (7.0)

Desde a 7.0, a escolha principal do Repouso é o **modo**, no topo do menu (**Repouso › Modo**) e na janela **Ajustes** do painel. Cada modo decide de uma vez o que aparece na tela de descanso e no painel: o modelo, as seções e a ordem. As listas de seções, as opções de cada modelo e o modelo por horário saíram do menu.

| Modo | Tela de descanso | Painel |
|---|---|---|
| **Completo** (padrão) | relógio, clima, agenda, tarefas, livros e o trecho do dia | clima, agenda e semana, tarefas, livros, sua leitura e trecho do dia |
| **Leitura** | o livro aberto (capa, capítulo, último grifo), a noite e amanhã, próximas leituras e personagens | livros em cima, sua leitura em barras, trecho do dia, clima e agenda (sem tarefas) |
| **Agenda** | data, clima e os próximos compromissos em letra grande | tarefas em destaque, agenda e semana, clima (sem livros nem estatísticas) |
| **Almanaque** | data, clima, sol, estação, feriado, agenda do dia, manchetes, trecho e capa | o Almanaque na página Hoje (7.0.4) |
| **Capa** | a capa do livro aberto, grande, com o progresso | a capa grande na página Hoje (7.0.4) |
| **Calmo** | um trecho grifado grande, com a data e o clima | o trecho grifado grande na página Hoje (7.0.4) |
| **Automático** | muda com a hora (abaixo) | muda com a hora |

**Um modo em cada tela (7.0.2).** O painel e a tela de descanso têm cada um o seu modo: escolha em **Modo do painel** e **Modo da tela de descanso** (no topo do menu) ou na janela **Ajustes** da página Hoje, que mostra os dois. A tabela acima diz o que cada modo mostra em cada tela; a coluna que vale é a da tela em que o modo está. Ao atualizar da 7.0.0 ou 7.0.1, o modo que você usava vale para as duas.

**Automático.** Troca o modo da tela (do painel, da tela de descanso, ou das duas) conforme a parte do dia. De início: de madrugada (0 às 5 h) **Calmo**, de manhã (5 às 12 h) **Agenda**, à tarde (12 às 18 h) **Completo** e à noite (18 às 24 h) **Leitura**. Desde a 7.0.1, escolha o modo de cada parte do dia em **Modo › Modo de cada horário** (desde a 7.0.2, um para cada tela) ou na janela **Ajustes** da página Hoje (com o Automático escolhido, ela mostra os quatro horários; toque num para escolher o modo dele). O menu mostra qual vale agora ("Modo: Automático (agora Leitura)"). A troca acontece ao abrir o painel, a cada minuto com ele aberto e antes de bloquear; com o Kindle bloqueado nada é gravado, e mesmo assim a tela de descanso sai com o modelo e as seções da parte do dia de agora.

**Ajustes de cada página (7.0.1).** A aba **Ajustes** do painel abre os ajustes da página que está na tela: **Hoje** (o modo, o modo de cada horário, os grupos de tarefas, fechar com um toque fora e o resumo da manhã), **Semana** (a faixa da semana no alto, feriados, calendário de cada evento, convites recusados, tarefas com prazo na agenda e atualizar os calendários), **Tarefas** (nova tarefa, projetos, atualizar, mostrar ou não os projetos na página e tarefas na agenda), **Notas** (a pasta ou nota no Kindle, o servidor WebDAV, sincronizar e navegar no cofre) e **Notícias** (os grupos de feeds e atualizar). Um toque num ajuste troca na hora e o painel é redesenhado; os itens com › abrem uma janela ou fazem a ação. **Mais ajustes…** abre o menu completo.

**O que continua ajustável.** Ficam no menu só as escolhas que não mudam o que aparece: o grifo do dia, as metas de leitura, o relógio e a letra, o idioma, os toques, a bateria e o rodapé, e o comportamento do painel (resumo da manhã, refresh). Na janela **Ajustes** do painel: os ajustes da página na tela (veja acima).

**Atualizando de uma versão anterior.** Na primeira abertura da 7.0, o Repouso escolhe o modo mais parecido com o que você usava (modelo por horário → Automático; Leitura, Capa, Almanaque; Grifo do dia → Calmo; Mínima ou tarefas em destaque → Agenda; o resto → Completo) e aplica os ajustes dele. As seções que você tinha desmarcado à mão passam a seguir o modo; para ver menos, escolha um modo mais enxuto (Calmo, Agenda).

## Tela de descanso e painel

### Tela de descanso
**Repouso › Usar como tela de descanso** (ligado por padrão). Quando o Kindle dorme, a tela de descanso substitui a imagem do KOReader.

> Com o aparelho suspenso, a tela e-ink não é redesenhada. Por isso o relógio mostra **a hora em que o aparelho dormiu**, e a barra superior mostra, discreto, o nome do modelo em uso (6.4; antes "Em repouso"). Para um relógio ao vivo, use o painel.

A primeira linha do diagnóstico é um resumo: "Resumo: tudo certo" ou o que precisa de atenção (outro plugin por cima, bloqueio lento, dados velhos, modo seguro, tela de emergência, pouca memória).

Se a tela de descanso não aparecer em alguma situação (por exemplo, com o livro aberto), use **Repouso › Atualização e ajuda › Testes e diagnóstico › Diagnóstico da tela de descanso** logo depois de acordar o aparelho. Ele mostra:
- se outro plugin está interceptando a tela de descanso;
- onde foi a última suspensão (livro aberto ou biblioteca) e o resultado;
- quanto tempo a tela levou para aparecer, por etapa (dados, montagem, desenho, tela): se o bloqueio parecer lento, é aqui que se vê onde está a demora;
- o último erro.

**Bloqueio seguro.** Antes de mostrar a tela de descanso, o plugin a desenha fora da tela para pegar qualquer erro, e é essa mesma imagem que vai para a tela (não desenha duas vezes); se algo falhar, mostra uma versão simples (sem capas e ícones); se ela também falhar, uma tela de emergência com a capa e o título do livro que você está lendo, a data, a hora do bloqueio e a bateria; e, em último caso, a proteção padrão do KOReader. Cada etapa do bloqueio é anotada; se o aparelho reiniciar no meio, o próximo bloqueio liga sozinho o **Modo seguro da tela de descanso** (sem ícones e sem capas) e o diagnóstico mostra em que etapa parou. Desligue o modo seguro no menu quando quiser testar de novo (ao instalar uma versão nova, o modo seguro que ligou sozinho é desligado uma vez). Os ícones do clima também podem ser desligados em **Clima › Ícones do clima**.

**Proteção contra erros.** Os toques, os botões das janelas, as janelas de texto (cidade, coordenadas, URL), os itens do menu, as ações rápidas do SimpleUI, os gestos e o relógio do painel rodam protegidos: se algo der errado, aparece "Repouso: algo deu errado, mas nada foi perdido." em vez de o KOReader fechar, e o erro fica no diagnóstico. Ao abrir, o plugin anota a versão no `crash.log` ("Repouso: versão 4.4.0").

**Estabilidade.** Downloads têm limite de 30 s no total (um servidor lento não prende a tela); os caches de calendário e clima são gravados por arquivo temporário (nunca ficam cortados se o aparelho dormir no meio); as capas nunca são liberadas enquanto podem estar na tela; tarefas em segundo plano e ações depois de desbloquear rodam protegidas; e as repetições dos calendários são calculadas depois de acordar, não na hora de bloquear.

**Testar configuração.** **Repouso › Atualização e ajuda › Testar configuração** liga o Wi-Fi e consulta cada calendário, o Mindwtr e o clima, com ✓ para o que funciona e ✗ com a solução para o que não funciona ("Calendário 2: HTTP 404 → o endereço não existe mais: confira a URL"). Não grava nada: a tela continua com os dados de antes. As URLs e a chave do clima não aparecem no resultado.

**Limpeza do cache.** Uma vez por dia, depois de baixar os calendários, o plugin apaga as cópias de calendários que saíram da lista (há mais de 7 dias) e arquivos temporários esquecidos. O diagnóstico mostra o tamanho do cache.

**Registro do Repouso.** **Repouso › Atualização e ajuda › Registro do Repouso** mostra os últimos eventos do plugin: início (com a versão e o aparelho), cada bloqueio, atualizações e erros. O arquivo fica em `koreader/repouso/.cache/repouso.log` (as últimas 200 linhas). Do bloqueio até acordar, as linhas esperam na memória e vão para o arquivo logo depois de acordar (7.1.1), para nada ser gravado com o Kindle dormindo. Mande-o junto com o `crash.log` se algo der errado.

**Erros com a solução.** As mensagens de atualização dizem o que fazer: "HTTP 403 → a URL secreta pode ter mudado: copie de novo nas configurações do Google Agenda", "timeout → conexão lenta: chegue mais perto do roteador", "certificate → confira a data e a hora do Kindle" e outras.

**Relatório para enviar.** **Repouso › Atualização e ajuda › Salvar relatório para enviar** (ou o botão **Salvar relatório** no registro) grava `koreader/repouso/repouso-relatorio.txt` com a versão, o aparelho, a memória em uso, as configurações, o diagnóstico e o registro. Ligue o Kindle no computador pelo USB e mande esse arquivo em vez de fotos. Endereços de calendário e do WebDAV aparecem só com o nome do servidor; senhas, a cidade e a pasta de livros não entram.

**Dados desatualizados.** Se calendários por URL, clima ou tarefas ficarem sem atualizar por mais que o dobro do intervalo automático (no mínimo 6 h), o canto superior direito troca "Em repouso" por **"atualizado há 7 h"** (ou "há 2 dias"). É o sinal de que falta Wi-Fi.

**Ver a tela de descanso agora** (**Atualização e ajuda**) mostra a tela exatamente como na suspensão, sem precisar bloquear o aparelho.

O plugin se mantém por cima de outros plugins que também interceptam a tela de descanso (o KOReader carrega os plugins em ordem alfabética). Ele reaplica a interceptação depois que todos carregam, ao abrir um livro e antes de cada suspensão.

**Hora na tela de descanso.** Bloqueado, o Kindle dorme e a tela fica parada (é isso que faz a bateria durar semanas), então a hora não anda. Por padrão, a tela de descanso mostra a data em destaque e "bloqueado às 21:47" numa linha discreta, para não parecer a hora atual. Em **Tela e aparência › Aparência › Hora na tela de descanso** escolha também **Só a data** ou **Relógio grande (fica parado)**. O painel sempre mostra o relógio andando.

**Modelo** (4.0; desde a 7.0 cada modo escolhe o seu, veja "Modos (7.0)"):
- **Completa**: tudo o que você escolheu em Seções e widgets (como antes).
- **Capa**: a capa do livro em leitura o maior possível (6.3: cerca de 415×620 na tela de 600×800), com a barra de progresso, o título e o autor e uma linha com a porcentagem, o tempo para terminar e "bloqueado às" embaixo; em cima, a barra de status (6.4). Sem livro em leitura, usa a primeira sugestão; sem nenhum livro, vira a Mínima.
- **Mínima**: o dia da semana grande, a data, "bloqueado às", o próximo compromisso de hoje (ou "Amanhã: …" à noite); a bateria fica na barra de cima (6.4). É a mais rápida de montar.
- **Leitura** (5.7): o livro em leitura (capa, título, progresso e tempo que falta), a leitura dos últimos 7 dias em números e barras e os personagens do capítulo (X-Ray), em letra maior. Veja "Leitura na tela de descanso e tarefas no painel (5.7)".
- **Grifo do dia** (5.1): um trecho que você grifou num livro recente, em letra grande no meio da tela, com a data e a hora do bloqueio em cima e o título e o autor embaixo. A letra diminui até o trecho inteiro caber. Sem grifos, mostra a Mínima.
- **Almanaque** (6.2): a data com o ano e, à direita, uma capa pequena do livro em leitura (6.3); o clima e a previsão dos próximos dias, o sol, a lua, a estação do ano e o próximo feriado (7.0.6: dinâmicos, veja "Almanaque dinâmico"), a agenda, as manchetes das notícias (7.0.5), os personagens do capítulo (fora de um livro, as próximas leituras) e um grifo, sem metas nem números de leitura. Veja "Opções unificadas, Almanaque e Capa (6.3)".

**O que cada modelo mostra (6.3).** Todos seguem a lista **Seções e widgets › O que aparece na tela de descanso**: o clima, a agenda, os livros, o grifo, os personagens e as estatísticas aparecem em cada modelo só se estiverem marcados lá. O que é do próprio modelo fica sempre: o livro na Capa e na Leitura, o trecho no Grifo do dia, a data no Almanaque.

**Modelo conforme a hora (5.3; na 7.0 virou o modo Automático).** Antes da 7.0: em **Modelo**, ligue **Mudar o modelo conforme a hora** e escolha em **Modelo por horário** um modelo para cada parte do dia: madrugada (0 às 5 h), manhã (5 às 12 h), tarde (12 às 18 h) e noite (18 às 24 h). A parte sem escolha ("A de cima") usa o modelo principal.

Com a mudança por horário ligada, o item **Modelo** mostra qual modelo vale agora ("Modelo: leitura (conforme a hora; agora completa)"). (A "combinação sugerida" da 5.3.1 saiu do menu na 6.6: uma boa escolha é madrugada **Mínima**, manhã **Completa** e tarde e noite **Leitura**.)

**Grifo do dia (5.3).** Em **Livros e leitura › Grifo do dia vem de**, escolha **Livros recentes** (padrão) ou **Só o livro atual** (o último aberto; sem grifos nele, usa os recentes). No painel, toque no trecho do dia para ver o próximo grifo; vale até a meia-noite.

**Medir a velocidade.** **Atualização e ajuda › Testes e diagnóstico › Medir a velocidade do bloqueio** monta a tela de descanso uma vez, com o tempo de cada etapa, e depois 10 vezes com os seus dados: média, melhor e pior caso, a primeira montagem e a memória livre antes e depois. Acima de 2 segundos, sugere o que desligar.

### Painel
**Repouso › Abrir o painel**, um gesto ou um atalho do SimpleUI (veja abaixo).

- **Páginas** (4.0, ligado; **Tela e aparência › Painel › Páginas**): **Hoje** (o painel de sempre), **Semana** (os próximos 7 dias, um bloco por dia, os livres numa linha discreta; sobrando espaço, os eventos da semana seguinte; desde a 6.0.1 a página é só da agenda: a leitura da semana fica na tela de descanso), **Tarefas** (foco, para hoje, próximas ações, próximos prazos, aguardando e cada projeto com "7 de 9" e uma barra de progresso; o toque abre a tarefa). Desde a 6.6.1, **Notas** (as anotações do Obsidian e os seus plugins; veja a seção da 6.6.1) e **Notícias**. A página **Leitura** das versões 4.0 saiu de vez na 4.5.0: os cartões de leitura, o modelo Leitura da tela de descanso e a janela **Leitura da semana** mostram o mesmo. Deslize para a esquerda ou para a direita, ou toque nos nomes embaixo; a última aba, **Fechar** (6.6.2), fecha o painel. Desligado, o painel tem só a página de hoje, sem os nomes embaixo, e um toque fora das áreas fecha.
- O relógio é atualizado na virada de cada minuto, com refresh "ui" (sem piscar).
- Um refresh completo a cada 15 min limpa os fantasmas do e-ink (configurável).
- **Atualizar só o relógio a cada minuto** (ligado; **Tela e aparência › Painel**): quando só os números da hora mudam, o e-ink atualiza apenas a faixa do relógio, com menos piscadas e menos bateria. Se a agenda, as tarefas, o clima ou a bateria mudarem, a tela toda é redesenhada.
- **Ícones noturnos**: depois do pôr do sol (pela previsão; sem ela, das 18 h às 6 h), céu limpo e parcialmente nublado aparecem com a lua.
- **Painel aberto** (no menu principal, desde a 6.0.3): **Bloquear como o KOReader**, **Não bloquear na tomada** (padrão) ou **Nunca bloquear**. Com o painel aberto e parado, o KOReader bloqueia depois do tempo de "suspender após" (15 min, de início). Nas opções que não bloqueiam, o painel avisa o KOReader a cada minuto, como se houvesse um toque, o que também segura o relógio de bloqueio do próprio Kindle (antes da 6.0.3 o Kindle bloqueava mesmo assim). Só vale com o painel na frente: livros, menus e a biblioteca bloqueiam normalmente, e ao fechar o painel tudo volta ao normal. **Nunca bloquear** gasta bateria; com a economia de bateria ligada, só vale na tomada.
- **Toques** (desligue em **Tela e aparência › Seções e widgets › Toques na tela** para que qualquer toque só feche):
  - **livro** (lendo agora ou próxima leitura): fecha a tela e abre o livro;
  - **agenda**: abre a janela da agenda com os próximos 14 dias, agrupados por dia, com horário, local e calendário;
  - **clima**: abre a previsão completa;
  - **em outro lugar** (o relógio, por exemplo): fecha.
- Na **tela de descanso**, o toque desbloqueia o aparelho como sempre. Se ele cair num livro, na agenda ou no clima, a ação correspondente abre logo depois de desbloquear.
- As janelas seguem o visual do SimpleUI: cantos arredondados, título em negrito, botões no rodapé, "×" para fechar. Toque fora da janela também fecha. Quando o conteúdo não cabe, use **‹ ›** ou deslize para o lado. A janela da agenda tem sempre o mesmo tamanho, em todas as páginas.
- **Toque longo**: num livro, abre os detalhes do livro; em outro lugar, atualiza calendários, clima e sugestões.
- A cada 30 min tenta atualizar clima e calendários, se o Wi-Fi estiver conectado.

## Resumo da manhã e outros extras

- **Resumo da manhã** (**Tela e aparência › Painel**): a primeira vez que o painel abre no dia, entre 5 h e 11 h, mostra por cima os eventos, as tarefas e o tempo de hoje em letras grandes.
- **Meta da semana na tela de descanso**: com a meta diária ligada, "Semana: 3 h 10 de 3 h 30" com uma barrinha (últimos 7 dias contra 7 vezes a meta).
- **Meta do ano** (4.0, **Seções e widgets › Meta do ano**): "2026: 17 de 24 livros", com uma barrinha. Conta os livros marcados como terminados neste ano entre os abertos neste ano (até 400 do histórico). A contagem é feita fora do bloqueio, no máximo uma vez por hora.
- **Rodapé "Bloqueado"** (4.8, **Tela de descanso › Rodapé "Bloqueado"**, ligado de início): embaixo da tela de descanso, um cadeado e como voltar ("aperte o botão de ligar", "toque na tela" ou "faça o gesto de saída", conforme *Proteção de tela › Manter a tela de descanso* do KOReader). Separa a tela de descanso do painel, que tem as abas no mesmo lugar.
- **Reading Insights** (4.7, **Seções e widgets › Usar o Reading Insights**, ligado de início): se o plugin Reading Insights estiver instalado, tocar nos cartões de leitura abre a janela dele; a meta do ano vem dele quando a do Repouso está em 0; e a contagem de livros terminados no ano é a mesma que ele mostra (lida do cache dele, só quando o arquivo muda). Só leitura: o Repouso não muda nada no Reading Insights. Se a janela dele falhar, abre a do Repouso. Sem o plugin, nada muda.
- **Gráfico das próximas 24 horas** (4.0): na janela do clima, sob as próximas horas, a temperatura hora a hora (pontos) e a chance de chuva (barras). Precisa da previsão por hora (Open-Meteo ou Pirate Weather, baixada de novo depois de atualizar o plugin).
- **Tamanho da letra** (4.0, **Tela e aparência › Aparência**): pequena, média ou grande, em todos os textos do painel e da tela de descanso. Com letra grande e pouco espaço, os livros aparecem em lista, sem capas.
- **Idioma** (4.0, **Tela e aparência › Aparência › Idioma / Language**): as telas, as janelas, os nomes dos dias e meses, as condições do tempo e os principais itens do menu em português, inglês ou espanhol. "O do KOReader" segue o idioma do KOReader (português para pt, espanhol para es, inglês para os outros). Quem já usava o plugin antes da 4.0 continua em português. Desde a 5.4, o menu inteiro e as janelas também; as explicações longas do menu (ajuda ao segurar um item) continuam em português.
- **Modo viagem** (no topo do menu): sem clima e sem downloads automáticos de calendários, tarefas e atualizações. A tela mostra o que já está guardado; um toque longo no painel ainda atualiza tudo.
- **Calendário de cada evento: nome ou símbolo** (**Agenda e tarefas**): com símbolos (● ◆ ▲ …), cada evento ocupa menos espaço e a legenda aparece ao lado de AGENDA.
- **Tempo do bloqueio no canto** (**Painel**): mostra quanto a última tela de bloqueio levou para aparecer. Acima de 2 segundos, "bloqueio lento" aparece mesmo desligado; toque para ver o diagnóstico.
- **Exportar e importar configurações** (**Atualização e ajuda › Cópia das configurações**): grava e lê `koreader/repouso/repouso-config.lua`. O arquivo pode ter os endereços secretos dos calendários e a chave do clima (não compartilhe); senhas não vão para ele. Importar aceita só as opções conhecidas, com o tipo certo, e não executa nada do arquivo.
- **Faixa da semana** (**Agenda e tarefas**): os sete dias sob a data, com um ponto nos dias com evento. Toque nela, no relógio ou na data para ver o **mês inteiro**; toque num dia marcado para ver os eventos dele (‹ Anterior / Próximo › até 12 meses).
- **Lembrete de tarefas** (**Agenda e tarefas**): tarefas do Mindwtr com hora também ganham o aviso "Em 10 min · Tarefa: …".
- **Esconder eventos por palavra** (**Agenda e tarefas**): uma palavra por linha; eventos com ela no título somem da tela e das janelas (maiúsculas e acentos não importam).
- **Reiniciar sozinho depois de atualizar** (**Atualização e ajuda › Atualizar plugin**): depois de instalar, pergunta se reinicia agora; se o painel estiver aberto e ninguém mexer, reinicia em 1 minuto. "Depois" cancela.
- **Medir a velocidade do bloqueio** (**Atualização e ajuda › Testes e diagnóstico**): monta a tela de descanso fora da tela e mostra o tempo de cada etapa (6.0: junto com a medição de 10 vezes).
- **Pouca memória**: com pouca memória livre (3% da RAM, entre 12 e 40 MB), as capas guardadas são descartadas. Se a memória continuar baixa, o painel fica sem capas até ela voltar (com 10 MB de folga), em vez de decodificar tudo de novo a cada vez; a tela de descanso mostra só capas já prontas, como a pequena do livro aberto (5.8), que nunca é descartada.
- **Seções por uso** (**Tela e aparência › Seções e widgets**): **O que aparece no painel** e **O que aparece na tela de descanso** escolhem as seções de cada um (clima, agenda, faixa da semana, tarefas do dia, livros, estatísticas, meta da semana, trecho do dia). De início, a faixa da semana fica só no painel e a meta da semana só na tela de descanso. Por exemplo: o painel com agenda e tarefas, a tela de descanso só com o livro e o clima. Uma seção desligada no menu dela fica cinza nas duas listas (Tarefas do dia precisa também de **Resumo de hoje sob a data**; Meta da semana, da meta diária).
- **Tela de descanso** (**Tela e aparência › Tela de descanso**): ordem própria das seções (igual à do painel, agenda em cima ou livros em cima). Até a 6.2 havia também **À noite, só livro e leitura**; na 6.3 ela virou o modelo por horário (Leitura na noite e na madrugada).
- **À noite, o primeiro compromisso** (6.3: **Tela de descanso › Opções dos modelos**): das 18 h às 5 h, nos modelos Mínima, Capa e Grifo do dia, uma linha discreta "Amanhã: 08:00 Reunião" (depois da meia-noite, "Hoje: …").
- **Bateria em dias** (**Tela de descanso**): "Bateria 86% · ~22 dias", pelo ritmo de descarga desde a última recarga (amostras guardadas ao acordar). Aparece depois de 12 horas fora da tomada.
- **Esconder convites recusados** (**Agenda e tarefas**, ligado): no Google Agenda, o endereço iCal secreto traz também os convites que você recusou. O plugin reconhece a sua resposta pelo nome do calendário principal (o seu e-mail) e esconde esses eventos da tela e das janelas. Outros calendários não mudam.
- **Mês e semana**: na janela do mês, **Semana** mostra os próximos 7 dias em lista; **‹ Mês** volta.
- **Tema no toque longo**: no painel, um toque longo no relógio ou na data troca entre claro e escuro (fixo). O automático volta em **Tela e aparência › Aparência**.
- **Painel**: **CONTINUAR ›** sobre o livro abre o último livro quando nenhum está aberto; no canto de cima, "atualizado 21:10" diz quando chegaram os dados e o toque atualiza tudo (sem internet, avisa que os dados continuam os mesmos). Ao acordar o Kindle com o Wi-Fi ligado, dados velhos são atualizados sozinhos.

## Compatibilidade com o SimpleUI

O plugin foi feito para **conviver** com o SimpleUI, sem disputar as mesmas telas:

- **Não altera** o FileManager, a home, a barra de navegação inferior nem a barra superior do SimpleUI. A tela de descanso é uma tela cheia própria, por cima de tudo, e ao fechar o SimpleUI volta como estava.
- **Visual alinhado**: fundo branco, Noto Sans (as fontes do KOReader), rótulos de seção em maiúsculas pequenas e cinza, separadores finos, capas com borda fina, bastante espaço em branco. Tudo em tons pensados para e-ink, e funciona com o modo noturno do KOReader.
- **Capas**: vêm do mesmo cache do Navegador de capas usado pelo SimpleUI. Nada é indexado em dobro.
- **Ações rápidas do SimpleUI**: o Repouso registra oito ações na lista de ações rápidas do SimpleUI (pela API pública dele, `QA.register`): **Repouso** (abre o painel), **Agenda**, **Clima**, **Notícias**, **Tarefas**, **Nova tarefa** (abre direto o teclado; 6.0.2), **Leitura** (a leitura da semana) e **Livro atual** (os detalhes do livro em leitura; 6.1). As duas últimas também existem como gestos: `Repouso: leitura da semana` e `Repouso: livro em leitura`. Para usar: SimpleUI › Ações rápidas (ou a barra inferior / um módulo da home) › adicionar → escolha "Repouso". O ícone e o nome podem ser trocados no próprio SimpleUI. Se não aparecerem, veja **Repouso › Atualização e ajuda › Testes e diagnóstico › Diagnóstico da tela de descanso** ("Ações rápidas do SimpleUI: 8 registradas").
- **Ações do Dispatcher**: `Repouso: painel`, `Repouso: atualizar calendários e clima`, `Repouso: agenda (14 dias)`, `Repouso: previsão do tempo`, `Repouso: notícias (RSS)`, `Repouso: tarefas do Mindwtr` e `Repouso: nova tarefa no Mindwtr`. Ficam em **Configurações › Gestos** e em qualquer atalho ou botão que aceite ações do KOReader, inclusive no SimpleUI, se a sua versão permitir atalhos com ações do sistema.
- **API para outros plugins e patches** (`PluginShare.repouso`):

```lua
local PluginShare = require("pluginshare")
PluginShare.repouso.show()                 -- abre o painel
PluginShare.repouso.build("standby")       -- widget de tela cheia
PluginShare.repouso.getEvents()            -- lista de eventos
PluginShare.repouso.getWeather()           -- previsão em cache
PluginShare.repouso.getSuggestions()       -- lista de livros sugeridos
```

> A API interna do SimpleUI (para registrar módulos novos na home) não foi usada, porque não é documentada e muda entre versões. A integração usa só mecanismos públicos do KOReader, então continua funcionando quando o SimpleUI é atualizado.

## Voltar à versão anterior

A cada atualização (5.2 em diante), o Repouso guarda a versão instalada numa pasta oculta, `.anterior`, dentro da pasta do plugin. **Atualização e ajuda › Atualizar plugin › Voltar à versão anterior** troca as duas de lugar, sem internet: dá para voltar de novo pelo mesmo item. Configurações, calendários e notícias salvas ficam fora da pasta do plugin e não mudam. Antes de trocar, o Repouso confere cada arquivo da cópia; se algum estiver estragado, não troca nada. Depois, reinicie o KOReader.

## Janela da bateria

**Ver agora › Bateria** (5.1), ou um toque em "Bateria x%" no alto do painel e da tela de descanso (6.0.2), mostra o nível, quantos dias a bateria ainda dura e o ritmo desde a última recarga (precisa de 12 h fora da tomada e 2% de queda), quanto o painel gastou aberto desde a recarga (fora da tomada; o tempo com o Kindle bloqueado não conta), o estado da economia de bateria e o nível ao fim de cada dia. As medidas recomeçam a cada recarga. O nível de cada dia aparece num gráfico de barras (5.3); se o painel gastar 2% ou mais por hora e a economia de bateria não estiver ligada, a janela sugere ligá-la.

## Kindle Basic 3: observações

- É preciso ter jailbreak e o KOReader instalado (KUAL ou atalho).
- **Kindles com ofertas especiais (propaganda)**: nesses aparelhos o KOReader não controla a tela de suspensão, e o sistema mostra o anúncio. O painel funciona normalmente. Para usar a tela de descanso, remova as ofertas especiais.
- O modo **"desbloquear com gesto"** da proteção de tela do KOReader depende de um widget próprio do KOReader. Com essa opção ativa, o plugin mantém a proteção de tela padrão do KOReader. Use "toque para sair" ou "sem atraso".
- **Data e hora** vêm do relógio do sistema. Se o dia da semana ou a hora aparecerem errados, ajuste o fuso horário e a hora nas configurações do Kindle. O KOReader usa o horário do sistema.
- Varredura de livros: no máximo 400 arquivos e 4 níveis de pastas, para não deixar o Kindle lento ao dormir.

## Arquivos

| Arquivo | Função |
|---|---|
| `_meta.lua` | Nome e descrição do plugin |
| `main.lua` | Configurações, tela de descanso, Dispatcher, atualização |
| `repouso_menu.lua` | O menu do plugin (partes em `repouso_menu_main.lua`, `repouso_menu_looks.lua` e `repouso_menu_help.lua`) |
| `repouso_battery.lua`, `repouso_looks.lua`, `repouso_news.lua`, `repouso_wizard.lua`, `repouso_events.lua`, `repouso_reading.lua`, `repouso_checks.lua`, `repouso_actions.lua` | Partes do `main.lua` por assunto (5.4): bateria, modelos e tema, notícias, configuração guiada, eventos, leitura, testes de configuração e toques |
| `repouso_lock.lua` | Tela de descanso: interceptação, bloqueio seguro, diagnóstico e medição do desempenho |
| `repouso_caldav.lua` | Calendários CalDAV com usuário e senha do Armazenamento em nuvem |
| `repouso_i18n.lua` | Idioma (português, inglês, espanhol), nomes de dias e meses |
| `repouso_i18n_texts.lua` | Textos traduzidos (telas e janelas) |
| `repouso_i18n_menu.lua` | Textos traduzidos do menu (5.4) |
| `repouso_view.lua` | Layout (relógio, clima, agenda, livros) e temas claro/escuro |
| `repouso_view_weather.lua`, `repouso_view_lock.lua`, `repouso_view_pages.lua` | Partes do layout: bloco do clima, modelos da tela de descanso, páginas do painel (5.4) |
| `repouso_view_reading.lua` | Modelo Leitura da tela de descanso: livro, barras da semana e personagens (5.7) |
| `repouso_view_almanac.lua` | Modelo Almanaque (com a capa pequena, a previsão e os personagens, 6.3); linha do clima, estação do ano e agenda em destaque usadas pelos outros modelos (6.2) |
| `repouso_screen.lua` | Painel interativo (relógio ao vivo) |
| `repouso_icsparser.lua` | Leitor de iCalendar (sem dependências) |
| `repouso_calendarstore.lua` | Leitura da pasta `.ics`, de `calendarios.txt` e download das URLs |
| `repouso_bookadvisor.lua` | Livro atual e motor de sugestões |
| `repouso_tbr.lua` | Lista "Quero ler" (SimpleUI / coleções) |
| `repouso_weather.lua` | Clima (Open-Meteo ou Pirate Weather): previsão, cache e busca de cidade |
| `repouso_http.lua` | Download HTTP/HTTPS e leitura de JSON |
| `repouso_extras.lua` | Estatísticas de leitura, meta diária, resumo de hoje, lembretes e trecho do dia |
| `repouso_popup.lua` | Janela no estilo do SimpleUI (título, páginas, botões) |
| `repouso_panels.lua` | Conteúdo das janelas: agenda e detalhes do livro (partes em `repouso_panels_tasks.lua`, `repouso_panels_reading.lua`, `repouso_panels_news.lua` e `repouso_panels_weather.lua`, com o clima e a bateria) |
| `repouso_defaults.lua` | Configurações padrão (6.1) |
| `repouso_data.lua`, `repouso_xray.lua`, `repouso_context.lua` | Capas e sugestões; personagens do X-Ray; dados de cada tela (6.1: saíram do `main.lua`) |
| `repouso_view_top.lua`, `repouso_view_agenda.lua`, `repouso_view_books.lua`, `repouso_view_quote.lua` | Barra de cima e relógio; agenda; livros; grifo e personagens (6.1: saíram do `repouso_view.lua`) |
| `icons/` | Ícones do clima (SVG) |
| `repouso_simpleui.lua` | Ações rápidas do SimpleUI (Repouso, Agenda, Clima, Notícias, Tarefas, Nova tarefa, Leitura, Livro atual) |
| `repouso_updater.lua` | Verificação e instalação de novas versões a partir do GitHub |
| `repouso_safe.lua` | Proteção contra erros nos toques, botões e relógio; gravação atômica |
| `repouso_mindwtr.lua` | Tarefas do Mindwtr pelo WebDAV (leitura; gravação de feita, amanhã e nova em `repouso_mindwtr_write.lua`) |
| `repouso_saved.lua` | Notícias salvas: notas em Markdown (para ler depois e para o Obsidian) |
| `repouso_vault.lua` | Cofre do Obsidian: sincronização com um servidor WebDAV nos dois sentidos (6.6) |
| `repouso_vaultnav.lua`, `repouso_panels_vaultlocal.lua` | Cofre no Kindle (7.2): índice, pastas, busca, ligações, títulos, nota do dia, fixadas; as janelas do navegador, da busca, dos títulos e das ligações |
| `repouso_vaultnotes.lua`, `repouso_panels_notes.lua` | Página Notas: ler, anotar (título do dia), criar (modelo com propriedades) e editar notas do cofre; janelas da nota e caixas de texto (6.6.1, 6.6.2) |
| `repouso_mwqueue.lua` | Fila do Mindwtr: mudanças feitas sem Wi-Fi, enviadas quando conectar |
| `repouso_notes.lua` | Nota do livro: lê a nota em Markdown do Tomedown (só leitura) |
| `repouso_rss.lua` | Notícias: lista de feeds do RSS Reader (ou feeds.txt), leitura de RSS/Atom e cache |
| `repouso_holidays.lua` | Feriados do Brasil (nacionais calculados com a Páscoa, estaduais e `feriados.txt`) |
| `repouso_log.lua` | Registro próprio do plugin (`.cache/repouso.log`) |
| `tests/` | Testes automáticos (não são necessários no Kindle) |

As configurações ficam em `koreader/settings/repouso.lua`.

## Testes

Os testes rodam fora do Kindle, com LuaJIT e luafilesystem, usando imitações dos módulos do KOReader:

```sh
cd repouso.koplugin
luajit tests/run_all.lua            # todos
luajit tests/run_all.lua test_ics   # só um arquivo
```

Eles cobrem: o leitor de `.ics` (repetições e fusos), os calendários e as etiquetas, as estatísticas, as janelas (clima e agenda, inclusive o tamanho fixo da agenda), a atualização do plugin, a meta diária, o resumo de hoje, os lembretes, o tema pelo pôr do sol, os detalhes do livro ("Hoje não" / "Nunca"), a proteção contra erros, a ausência de variáveis globais esquecidas (o tipo de erro que fechava o KOReader na 2.3), o tema escuro sem blocos brancos, as tarefas do Mindwtr (endereço, datas com fuso, criptografia, senha errada, servidores do Armazenamento em nuvem, navegação de pastas e detalhes das tarefas), o registro do plugin, o relatório sem dados privados, o aviso de dados desatualizados, a chuva por hora, as tarefas na agenda, as capas nunca liberadas enquanto estão na tela, o trecho do dia, a lista "Quero ler" e as sugestões, o layout (144 combinações de opções, com e sem o botão das tarefas, precisam caber em 600×800; capas e títulos das duas colunas alinhados), a interceptação da tela de descanso, os modelos da tela de descanso, as páginas do painel, o tamanho da letra, as metas, o gráfico do clima, o CalDAV com servidores simulados, a nota do livro do Tomedown, as notícias (RSS, Atom, datas com fuso, feed fora do ar, lista do RSS Reader rodando sem acesso a nada), a tela de emergência com o livro, o texto completo das notícias (inclusive páginas mal formadas), as traduções (todo texto marcado tem inglês e espanhol) e os calendários difíceis (última sexta do mês, último dia útil, horário de verão de outro país). O GitHub Actions roda os testes em três fusos horários a cada mudança.

Para conferir o plugin contra uma versão do KOReader, aponte `KOREADER_SRC` para uma cópia do código-fonte do KOReader: o teste `test_koreader_api` lê esse código (não executa nada) e confere se todos os módulos e funções do KOReader que o Repouso usa existem lá. Sem a variável, ele é pulado.

```sh
KOREADER_SRC=~/koreader luajit tests/run_all.lua test_koreader_api
```

## Limitações conhecidas

- `TZID` desconhecido e sem `VTIMEZONE` no arquivo é tratado como o fuso do aparelho.
- `RRULE` com `BYWEEKNO`, `BYHOUR`, `BYMINUTE`, `BYSECOND` ou repetição por hora/minuto não é suportado: aparece só a primeira ocorrência. O diagnóstico mostra quantos eventos estão nessa situação.
- O CalDAV foi testado com respostas simuladas, não com cada servidor.
- O tempo restante do livro é uma estimativa pelo seu ritmo médio e precisa de pelo menos 5 páginas registradas pelas Estatísticas.
- Na tela de descanso, o relógio fica parado na hora em que o aparelho dormiu (limitação do e-ink suspenso).

## Conexão fraca e atualização (5.3.1)

- **Atualizar** mostra a etapa em andamento ("Atualizando clima… (2 de 4)"). Um toque na mensagem cancela as etapas que faltam.
- Numa falha de rede (tempo esgotado, sem rota), a atualização para e diz o motivo, em vez de tentar cada calendário, feed e fonte do clima e prender a tela.
- Depois de uma falha, o que é automático espera alguns minutos antes de tentar de novo. Conectar o Wi-Fi de novo libera na hora. O **Diagnóstico** mostra quando isso está acontecendo.
- **Tarefas › Atualizar** baixa só as tarefas do Mindwtr. **Agenda › Atualizar** baixa calendários e tarefas. O **Atualizar** do menu baixa tudo, notícias incluídas.
- Ao bloquear, a tela de descanso só usa dados já prontos (sugestões, grifo do dia, estatísticas), calculados ao acordar ou ao abrir um livro.

## Polimento (5.4)

- **Livro aberto e pouca memória**: se, ao bloquear com um livro aberto, a memória livre estiver abaixo do dobro do limite de "pouca memória" (3% da RAM, entre 12 e 40 MB), aquele bloqueio usa só capas já preparadas (desde a 5.8; antes saía sem capas). O painel não muda. O **Diagnóstico** mostra "último bloqueio com pouca memória".
- **Economia de bateria**: com ela ligada, procurar nova versão e baixar o texto completo das notícias só acontecem com o Kindle na tomada.
- **Fila do Mindwtr**: se o envio do que esperava o Wi-Fi falhar, a janela Tarefas mostra "N não enviada(s)" e o erro; o Repouso tenta de novo na próxima conexão.
- **Configurações**: um valor de tipo errado no arquivo de configurações vale como o padrão daquele ajuste. Um número guardado como texto ("30") é aceito.

## Atualização interrompida (5.4.1)

A atualização baixa todos os arquivos para uma pasta temporária (`.update`, dentro da pasta do plugin) e só depois troca os instalados, um por vez, gravando cada um inteiro. Se o KOReader fechar durante a troca, a próxima abertura termina o que faltava (o registro do Repouso anota "atualização interrompida terminada ao abrir"). Se ele fechar durante o download, nada instalado muda e a próxima atualização começa do zero.

Se mesmo assim o KOReader não abrir depois de uma atualização: ligue o Kindle no computador, apague `koreader/plugins/repouso.koplugin` e copie a pasta da versão nova no lugar. Configurações (`koreader/settings/repouso.lua`), calendários e notícias salvas (`koreader/repouso/`) ficam fora dela.

## Bloqueio com livro aberto (5.4.2)

Com um livro aberto, a tela de descanso usa só o que já foi preparado com o aparelho acordado:

- **Estatísticas**: o tempo de hoje, a sequência de dias e o total do livro são consultados ao abrir o livro e, no máximo, a cada 10 minutos de leitura. Isso acontece quando o leitor está parado. Ao bloquear, o banco de leitura não é aberto. O "faltam ~" é refeito para a página atual.
- **Capas**: a capa do livro atual é preparada com o aparelho acordado (desde a 5.8, também logo ao abrir o livro; veja "Estabilidade (5.8)"). Uma capa que não estiver pronta fica de fora daquele bloqueio, e aparece o cartão com título e autor.
- O **Diagnóstico** mostra "Bloqueio com livro aberto: leve" depois de um bloqueio assim.
- **Outros plugins**: o Diagnóstico avisa quando o Customisable Sleep Screen exporta os dados do livro a cada bloqueio (o padrão dele). Essa exportação grava no banco de leitura enquanto o Repouso monta a tela. Se o bloqueio com livro aberto travar, desligue a exportação ao bloquear nesse plugin.

## Trecho do dia e modo sem framework (5.4.3)

- **Trecho do dia**: o texto aparece entre aspas curvas, limpo de quebras de linha e de aspas que já vinham no grifo. A fonte fica à direita, embaixo: "— Título, Autor". Títulos com mais de 28 caracteres perdem o subtítulo (depois de ". ", ": " ou travessão), e com vários autores aparece só o primeiro.
- **Sem framework**: o serviço do Kindle que avisa o KOReader do bloqueio é conferido só ao acordar, nunca ao abrir. Ele só é recriado quando a lista de serviços do Kindle (`lipc-probe -l`) veio completa e não o tem.

## Diagnóstico e ajustes (5.5)

- **Ver a tela de descanso agora** (Atualização e ajuda; até a 5.9 ficava em Testes e diagnóstico): monta a tela de descanso com os dados de agora e mostra em tela cheia, sem bloquear. Desde a 6.0 usa só o que já está preparado, como o bloqueio. Um toque fecha.
- **Reserva**: se a tela do Repouso e a de emergência falharem, quem mostra a tela é a proteção do KOReader. Se ela estiver em "manter a tela como está", o Repouso liga a mensagem de bloqueio do KOReader, para a página do livro não ficar parada na tela. O ajuste do KOReader não muda.
- **Registro de atividade**: o preparo do bloqueio e o preparo da leitura anotam no crash.log ("Repouso: começou: …" e "Repouso: terminou: …") e em `repouso/.cache/atividade.txt`. O bloqueio anota "Repouso: bloqueio começou" e "Repouso: bloqueio terminou". Se o KOReader fechar no meio de um preparo, a próxima abertura registra o que o Repouso fazia, e o Diagnóstico mostra o horário.
- **Trecho do dia**: em Tela e aparência › Seções e widgets › Grifo do dia (6.3), "Tamanho do trecho" (até 2, 3 ou 4 linhas) e "Livro e autor embaixo do trecho".
- **Local dos eventos**: com "mostrar local" ligado, um endereço que não cabe perde as últimas partes separadas por vírgula, em vez de ser cortado no meio.

## Convivência com outros plugins (5.6)

- **Preparo que espera**: antes de preparar a tela de descanso, o Repouso confere a memória livre e o plugin X-Ray do livro aberto. Com pouca memória (menos que o dobro do limite de "pouca memória") ou com o X-Ray pré-gerando, escaneando ou buscando em segundo plano, o preparo fica para 2 minutos depois, até 5 vezes. Depois disso ele desiste até o próximo momento de preparo (abrir ou fechar um livro, acordar o Kindle, ler mais 10 minutos). O bloqueio funciona do mesmo jeito sem o preparo, só monta mais coisas na hora.
- **Último travamento** (Diagnóstico): lê os últimos 64 KB do crash.log do KOReader, uma vez por sessão e só quando o Diagnóstico é aberto. Mostra a queda mais recente, as 3 últimas linhas antes dela com o plugin que as escreveu e se o Repouso estava no meio de algo. Caminhos, títulos e tudo depois de "/", "=" ou aspas são cortados.
- **Preparos pausados**: em Atualização e ajuda › Testes e diagnóstico, "Pausar os preparos em segundo plano até reiniciar o KOReader" e "Pausar os preparos sozinho depois de uma queda" (ligado de início). A pausa automática acontece quando o registro de atividade mostra que o KOReader fechou no meio de um preparo do Repouso.
- **Personagens do capítulo (X-Ray)**: na 6.3, um item da lista **Seções e widgets › O que aparece na tela de descanso** (ligado de início), que vale para todos os modelos. Precisa do plugin X-Ray com o livro já analisado. O Repouso pede ao próprio X-Ray quais personagens estão visíveis na página atual (a mesma regra de spoiler dele) e a descrição de cada um nesse ponto. Ordena pelos que mudaram mais perto do capítulo atual e guarda até 3, com a primeira frase da descrição. Isso é feito no preparo da leitura, com o aparelho acordado; o bloqueio só lê a lista, que vale apenas para o livro aberto. Com uma versão do X-Ray sem essas funções, a seção não aparece.

## Leitura na tela de descanso e tarefas no painel (5.7)

- **Modelo Leitura** (Tela e aparência › Tela de descanso › Modelo › Leitura): a tela de descanso fica toda para a leitura, em letra maior que a tela completa:
  - **o livro**: capa à esquerda e, ao lado, título, autor, porcentagem, página, a barra de progresso e o tempo que falta. Sem livro aberto, entra a primeira sugestão ("Próxima leitura");
  - **sua leitura**: três números grandes (hoje, média por dia nos últimos 7 dias e dias seguidos) e as barras dos últimos 7 dias. Com meta diária, uma linha tracejada marca a meta; os dias que a cumpriram ficam em destaque (preto; branco no tema escuro) e os outros em cinza; hoje vem em negrito;
  - **personagens do capítulo** (X-Ray): até 3, com espaço reservado e o capítulo atual à direita do rótulo. Aparecem neste modelo mesmo com a opção da tela completa desligada. Sem personagens prontos (5.7.1), a seção não aparece.
  Quando falta altura (letra grande, tela baixa), as barras ficam mais baixas e a capa sai antes de os personagens sumirem.
- **Por que os personagens não aparecem**: sem personagens prontos, a seção some da tela de descanso e o espaço fica para o resto. O motivo aparece no Diagnóstico ("X-Ray (21:40): …"): X-Ray não instalado ou de uma versão antiga, livro ainda não analisado, nenhum personagem até ali, ou o preparo ainda não rodou.
- **Barras sem abrir o banco no bloqueio**: os minutos dos 6 dias anteriores são lidos uma vez por dia, com o aparelho acordado, junto com as outras estatísticas. No bloqueio entra só o tempo de hoje já guardado. A janela Leitura da semana usa as mesmas barras (6.0.1).
- **Painel com as tarefas em destaque** (Agenda e tarefas › Calendário › Painel com as tarefas em destaque): na página Hoje, logo abaixo do relógio e do clima, aparecem as tarefas do Mindwtr (foco, para hoje, próximas ações e próximos prazos) em letra maior. A agenda vem depois, também maior. As tarefas usam até metade da altura e, se a agenda for curta, ficam com a sobra. Os livros e os cartões de leitura saem do painel (ficam para a tela de descanso), e as tarefas ao lado do clima e a linha "Tarefas: N para hoje" não se repetem. Toque numa tarefa para abrir e marcar como feita.
- **Tarefas protegidas**: um arquivo de tarefas do Mindwtr com algo inesperado não derruba mais o painel; a linha de tarefas some e o resto continua.

## Personagens a cada capítulo (5.7.1)

- **Troca de capítulo**: com "Personagens do capítulo" marcado na lista da tela de descanso (6.3; antes, também com o modelo Leitura em uso), virar a página para um capítulo novo refaz só a lista de personagens, 5 segundos depois e com o leitor parado. O capítulo vem do sumário do KOReader. Virar páginas dentro do mesmo capítulo não refaz nada. Com o X-Ray ou a memória ocupados, ou com os preparos pausados, fica para a próxima virada de página. O preparo completo da leitura continua a cada 10 minutos.
- **Modelos novos conforme a hora**: cada parte do dia aceita o modelo Leitura. A combinação sugerida agora usa a Mínima de madrugada, a Completa de manhã e a Leitura à tarde e à noite. Os personagens são preparados sempre que o Leitura vale em alguma parte do dia.
- **Capítulo só com número** (6.0.2): quando o sumário do livro traz só "1", "12." ou "IV", o rótulo dos personagens mostra "cap. 1" (antes aparecia o número solto à direita de PERSONAGENS). Títulos com palavras ficam como estão.
- **Frases sem reticências** (6.0.2): a descrição de cada personagem é encurtada até uma parte que caiba inteira: a frase toda, ou o trecho antes de uma vírgula ou travessão, ou palavra por palavra, sem terminar em "de", "e", "do"... Se nada couber, fica só o nome.
- **Seção escondida sem personagens**: se o X-Ray não estiver instalado, não tiver analisado o livro ou ainda não houver ninguém até ali, a seção some da tela de descanso. O motivo fica no Diagnóstico.

## Estabilidade (5.8)

- **Sem framework, nada espera o Kindle**: ao acordar, a lista de serviços do Kindle (`lipc-probe -l`) é pedida em segundo plano, com limite de 4 segundos, e lida 5 segundos depois. Se a lista não chegou inteira, nada é mexido e o próximo despertar confere de novo. Um teste impede que o plugin volte a ler a saída de um comando (`io.popen`), que faz o KOReader esperar.
- **Outros plugins na tela de descanso**: o Repouso intercepta a tela de descanso do KOReader e, se outro plugin interceptar depois dele, se põe por cima de novo no máximo 3 vezes por sessão. Depois disso o outro fica por cima e chama o Repouso por baixo. O registro e o Diagnóstico anotam "outro plugin também intercepta a tela de descanso".
- **Capa do livro aberto**: cerca de 10 segundos depois de abrir um livro, com o leitor parado, o Repouso prepara a capa dele num tamanho pequeno (até 60% da largura e 70% da altura da tela). Ela vem do cache de capas do KOReader ou, sem ela lá, do próprio livro. Fica guardada à parte, só para o livro aberto, e não sai em limpezas de memória nem quando o painel esconde os livros. No bloqueio, com pouca memória, as capas já preparadas continuam aparecendo; nada novo é decodificado.
- **Modelo Leitura**: capa de até 36% da altura e 44% da largura. Se não couber com os personagens, os espaços entre os blocos ficam pela metade e depois as barras da semana ficam mais baixas (até 56 px), antes de a capa diminuir. Os 3 personagens cabem também com letra grande.
- **Painel com as tarefas em destaque**: sem a barra "Semana" (meta de leitura da semana) embaixo da data.

## Convivência e nada que espere (5.9)

- **Downloads num processo separado**: calendários, clima e tarefas do Mindwtr são baixados num processo filho (como o Trapper do KOReader). O KOReader confere a cada meio segundo se ele terminou, contando só o tempo acordado. O filho trabalha numa cópia da memória: só grava os arquivos (sempre de forma atômica) e devolve uma tabela simples com as linhas do resumo, os ajustes e o estado da rede, que o KOReader aplica. Limite por etapa: o dobro do tempo total de um pedido mais 10 segundos; passou dele, o filho é encerrado e a rede fica marcada como fraca. "Cancelar" encerra o filho na hora; desligar ou reiniciar o aparelho também.
- **Fica no KOReader** (até a 5.9; na 6.0 também vão para o processo separado): as tarefas do Mindwtr com mudanças na fila (a fila é um ajuste que pode mudar durante o envio) e as notícias (já baixadas aos poucos). Sem `string.buffer` ou sem `ffi/util` com processos, ou com o ajuste "Baixar em um processo separado" desligado, tudo roda como na 5.8.
- **Diagnóstico**: linha "Downloads em processo separado" com o estado e a última etapa (resultado e duração).
- **Nome próprio**: o plugin fica em `package.loaded["repouso_main"]`; os módulos do Repouso o procuram por esse nome, e não pelo `main` que todo plugin usa.
- **Eventos compartilhados nunca consumidos**: `ReaderReady`, `PageUpdate`, `Suspend`, `Resume`, `NetworkConnected`, `CloseDocument`, `EndOfBook`, `FlushSettings`, `PowerOff` e `Reboot` devolvem sempre nada ao KOReader, mesmo com erro, e seguem para os outros plugins.
- **Testes de convivência**: um plugin simulado por cima da tela de descanso (estilo Storefront), o SimpleUI simulado (inclusive com a interface dele mudada) e a conferência de que o Repouso não cria globais nem muda `package.path`.

## Retrato do bloqueio (6.0)

- **O que é**: com o aparelho acordado e parado, o Repouso monta os dados da tela de descanso do mesmo jeito que o bloqueio faria (`buildContext("screensaver")`) e decodifica as capas das sugestões. Isso acontece no preparo do bloqueio: alguns segundos depois de acordar, ao fechar um livro e depois de cada atualização. Com um livro aberto, a capa pequena e os personagens do X-Ray continuam sendo preparados à parte (5.6 e 5.8).
- **No bloqueio** (`Safe.locking`), cada fonte devolve o que já leu, sem consultar o disco: calendários e a lista `calendarios.txt`, `feriados.txt`, o clima, as tarefas e a lista de itens do Mindwtr, o livro atual (histórico, configurações do livro e banco de capas), a identificação do livro para as estatísticas, as sugestões, a meta da semana e o grifo do dia. As estatísticas vêm sempre do último cálculo do dia; o banco de leitura nunca é aberto. Lendo, só a página atual vem do leitor (memória).
- **Ficam no disco**: a marca de etapa (`suspensao.txt`), que liga o modo seguro se o aparelho reiniciar no meio do bloqueio, e a leitura da memória livre em `/proc/meminfo`.
- **Dado novo**: o que o próprio Repouso grava (`Safe.writeFile`) invalida a memória daquele arquivo; o bloqueio seguinte lê de novo só ele. Downloads no processo separado também invalidam. Depois de cada atualização o retrato é refeito.
- **Sem retrato** (primeiro bloqueio depois de abrir o KOReader, ou um preparo adiado): lê do disco como na 5.9. O Diagnóstico mostra "Retrato do bloqueio: preparado às HH:MM · último bloqueio: tudo da memória" ou "lido na hora: …".
- "Ver a tela de descanso agora" e "Medir a velocidade do bloqueio" usam o mesmo modo do bloqueio.
- Um teste monta o bloqueio em todos os modelos, com e sem livro aberto, e falha se houver qualquer leitura de disco, abertura de banco, consulta ao histórico ou chamada ao X-Ray.

## Processo separado e configurações (6.0)

- **Notícias** e **envio da fila do Mindwtr** passam ao processo separado. A fila volta como estava ao começar; o KOReader tira da fila atual só o que foi enviado ou descartado. Enquanto o filho envia, `flushMindwtrQueue` e a atualização automática das notícias não começam outra vez pelo KOReader.
- **Limites por etapa**: calendários e clima, o dobro do tempo de um pedido mais 10 s; tarefas do Mindwtr, 180 s (o `data.json` pode levar 45 s para baixar e 60 s para enviar); notícias, o tempo de um pedido por feed mais 15 s (no máximo 300 s).
- O que o filho anota no diagnóstico volta com o resultado.
- **`settings_version`**: as conversões de configurações rodam uma vez. Versão 6: idioma português para quem já usava (configurações guardadas e nenhum idioma escolhido) e remoção das opções que saíram (3.7 a 4.5). Instalação nova começa na 6 e segue o idioma do KOReader.

## Toque ao acordar, tela calma e integrações (6.1)

- **Toque na tela de descanso ao acordar**: no padrão do KOReader (Proteção de tela › Manter a tela de descanso: não manter), a tela de descanso fecha no instante em que o aparelho acorda, e um toque nela nunca chegava; por isso os toques no livro, na agenda e no clima eram ignorados. Agora, com **Toques na tela** ligado, a tela do Repouso fica alguns segundos depois de acordar (**Seções e widgets › Ao acordar: 8 s para tocar**, de início; 5 s, 15 s ou "fechar na hora"): toque num item para abri-lo, em outro lugar para voltar ao que estava aberto; o botão de ligar bloqueia de novo; passado o tempo, volta sozinha. É o mesmo caminho do "manter por N segundos" do próprio KOReader, e nada muda nas configurações dele. Com "tocar para sair" ou "manter por N segundos" escolhidos no KOReader, vale o ajuste de lá. O rodapé diz "Bloqueado · aperte o botão de ligar e toque num item", e o Diagnóstico mostra o tempo em "Desbloqueio do KOReader".
- **Tela calma** (até a 6.2; na 6.3, desmarque Estatísticas, Metas e Tarefas na lista da tela de descanso, e quem tinha a Tela calma ligada já fica assim) (**Tela de descanso › Tela calma (sem metas nem números de leitura)**, desligada de início): em todos os modelos, tira o que mede produtividade (meta do dia, sequência, minutos lidos, barras da semana, metas da semana e do ano, tarefas e atrasos, dias de bateria e o "~64 dias no seu ritmo") e deixa a informação: hora, data, clima, agenda, o livro com a página e a porcentagem, o grifo e os personagens. O painel não muda.
- **Modelo Leitura sem estatísticas**: os personagens e o trecho do dia sumiam quando não havia estatísticas (ou quando elas não cabiam). Corrigido.
- **Detalhes do livro em leitura** (toque longo no livro, ação rápida **Livro atual** ou o gesto `Repouso: livro em leitura`): agora com os **personagens do capítulo** (os mesmos do X-Ray na tela de descanso, sem spoiler) e, com o plugin **AI Assistant** instalado e o livro aberto no leitor, o botão **Resumo (IA)**, que chama a ação pública "AI Recaps" do Assistant. O Repouso não mexe em nada do que o Assistant altera no KOReader; o Diagnóstico mostra "AI Assistant: ativo".
- **Código em arquivos menores**: nenhum arquivo passa de 1.000 linhas (um teste confere). O `main.lua` (1.932 linhas) e o `repouso_view.lua` (1.928) foram divididos sem mudar o comportamento: as telas montadas antes e depois da divisão saíram idênticas em todos os modelos, com e sem tema escuro.

## Cofre do Obsidian no Kindle (7.2)
- **Página Notas**: em cima, **+ Nova**, **Hoje**, **Cofre ›** e, com servidor, **Sincronizar** (numa nota só: **+ Anotar**, **Cofre ›**, **Sincronizar**). A lista mostra primeiro as notas fixadas (★), depois as mais recentes; a escolhida tem ▸ e sempre aparece, mesmo que venha do navegador. A seção dos outros plugins saiu desta página (eles continuam na linha do painel). Os botões da página respondem mesmo com **Toques na tela** desligado.
- **Caixas na área de leitura**: um toque numa caixa "○" marca a tarefa e grava na nota ("- [ ]" vira "- [x]"); outro toque desmarca. Só "[ ]" e "[x]" contam. O resto da área abre a edição. Com servidor, a sincronização roda em seguida.
- **Navegar no cofre** (**Cofre ›**, ou nos Ajustes da página): a cópia do cofre no Kindle, sem Wi-Fi. O subtítulo mostra o caminho ("Cofre › Projetos") e a contagem; cada pasta mostra quantas notas tem (contando as subpastas). Na raiz: **Fixadas**, **Abertas há pouco** (as 5 últimas) e **Todas**. **‹ Acima** volta à página da lista onde você estava. **Ordem** troca entre recentes e nome (fica guardada). **+ Nova aqui** cria a nota na pasta aberta. **No servidor** abre o navegador do servidor (com Wi-Fi). As pastas ocultas e as configurações não aparecem.
- **Buscar**: **Nome** procura no nome e no caminho, sem diferença de acentos nem maiúsculas (os que começam com o texto vêm antes). **Nome e texto** também lê as notas (até 600 notas, 256 KB de cada e 8 segundos; até 40 resultados) e mostra o trecho. A nota aberta pela busca tem **‹ Voltar** para os resultados.
- **Janela da nota**: na primeira linha, **Títulos**, **Ligações**, **☆ Fixar** e **Na página** (numa pasta); na segunda, **Anotar**, **Editar**, **Excluir** e **Fechar** (ou **‹ Voltar**, quando veio do cofre, da busca ou das ligações). Excluir uma nota aberta pelo cofre volta ao cofre.
- **Títulos**: a lista dos títulos (#) da nota, com o recuo do nível e a página; o toque abre a nota nessa página.
- **Ligações**: as [[ligações]] da nota, com o apelido quando há ([[Nota|apelido]]); o toque abre a nota ligada. A ligação é resolvida como no gitnotes.koplugin: caminho exato a partir da raiz do cofre, depois a mesma pasta da nota, depois o caminho mais curto (maiúsculas não contam). Ligações para notas que não estão no Kindle aparecem apagadas; anexos e imagens (![[ ]]) ficam de fora. **Procurar as notas que apontam para esta** lê o cofre só quando você pede (mesmos limites da busca).
- **Fixadas e abertas há pouco**: até 12 fixadas (a mais antiga sai) e as 10 últimas abertas, guardadas nas configurações (as abertas vão para o disco junto com os outros carimbos, minutos depois).
- **Nota do dia** (**Hoje**): segue o plugin Notas diárias do Obsidian (`.obsidian/daily-notes.json`, trazido pela sincronização): a pasta, o formato do nome e o modelo. Sem a configuração, `AAAA-MM-DD.md` na raiz. Se a nota não existe, é criada com o modelo (se ele estiver no Kindle), trocando {{title}}, {{date}}, {{time}} e {{date:FORMATO}}; sem modelo, com o começo de nota do Repouso.
- **Navegador do servidor**: o mesmo de antes, com a página guardada por pasta, **No Kindle** (quando há cópia) e os botões em duas linhas.
- **Memória e bateria**: o índice do cofre (só nomes, horas e tamanhos) fica na memória por 2 minutos e é esquecido a cada gravação ou sincronização. Os textos só são lidos na busca no texto e nas ligações de volta, quando você pede. Nada disso roda no bloqueio.

![Cofre no Kindle](cofre.png) ![Nota com títulos e ligações](cofre-nota.png)

## Modos e notas no painel (7.0)
- **Modos**: veja "Modos (7.0)". Cada modo liga as seções de uma tela e esconde as outras; o menu ficou com cerca de 260 itens (antes, 340).
- **Notas no próprio painel**: na página **Notas**, a nota aparece numa área de leitura (uma caixa), uma página por vez, sem abrir. Embaixo, **▲ Acima**, a página ("2 / 5"), **Abaixo ▼** e **Abrir ›**; tocar no texto abre a nota no teclado para editar (desde a 7.0.2; nota grande demais para o teclado: abre o Anotar). Com uma pasta, a lista mostra os títulos (o escolhido com ▸): tocar num título mostra o texto dele na área, e tocar de novo abre. Com uma nota só, a área começa no fim (as anotações mais recentes). A página vista fica guardada até a nota mudar ou o KOReader reiniciar. Um título nunca fica sozinho no pé de uma página. Notas muito longas mostram na área os últimos (ou primeiros) 150 parágrafos; o resto, ao abrir. A lista não lê mais o começo de cada nota: só o nome e a data.
- **TaskNotes (7.0.3)**: se você usa o plugin TaskNotes no Obsidian (uma nota por tarefa), o Repouso lê as tarefas na cópia do cofre no Kindle. Ele segue a configuração do TaskNotes (`.obsidian/plugins/tasknotes/data.json`, que a sincronização também traz): a pasta das tarefas, se uma nota vira tarefa pela etiqueta ou por uma propriedade, os nomes dos campos (status, prazo, data marcada…) e quais status contam como feitos. Sem essa configuração, usa os padrões do TaskNotes: pasta `TaskNotes/Tasks`, etiqueta `task`, status `done` = feita. As tarefas aparecem:
  - na página **Tarefas**, quando o Mindwtr não está configurado ou quando você escolhe **TaskNotes** nos Ajustes da página: **Para hoje** (prazo ou data marcada até hoje; as atrasadas primeiro, depois a prioridade), **Próximas datas** e **Sem data**. **+ Nova tarefa** cria a nota da tarefa na pasta do TaskNotes (o título no nome do arquivo, status e prioridade padrão, a etiqueta). Um toque numa tarefa mostra os detalhes, com **Feita** (grava o status de feita e a data de conclusão) e **Ver a nota**;
  - na linha **Dos seus plugins** ("TaskNotes: 3 para hoje (1 atrasada)") e na janela dela.
  As tarefas recorrentes aparecem no dia, mas são marcadas no Obsidian: o TaskNotes calcula a próxima vez pela regra de repetição. Tarefas arquivadas e feitas ficam de fora.
- **Uma nota para anotações, as tarefas pelo TaskNotes (7.0.3)**: com **uma nota só** escolhida, a sincronização traz essa nota, a pasta das tarefas do TaskNotes e a configuração dele, e nada mais. Na primeira vez vem a pasta padrão; se a sua for outra, ela vem na sincronização seguinte (depois que a configuração chegou).
- **A raiz do cofre (7.0.4)**: se a nota escolhida fica numa subpasta (ex.: `/Cofre/Diário/Kindle.md`), na primeira sincronização o Repouso procura, na pasta dela e nas de cima, a que tem a pasta `.obsidian` (a raiz do cofre) e passa a sincronizar a partir dela: a nota vira `Diário/Kindle.md` dentro do cofre (a cópia no Kindle muda de lugar junto, sem perder anotações), e a pasta do TaskNotes e a configuração das notas diárias passam a chegar. Essa conferência é feita uma vez para cada nota escolhida. Com a pasta inteira (não uma nota só), a pasta escolhida continua sendo a sincronizada: para as tarefas, escolha a raiz do cofre.
- **TaskNotes na página Tarefas (7.0.4)**: sem escolha nos Ajustes da página, o TaskNotes encontrado no cofre vem antes do Mindwtr. Escolhido o TaskNotes antes de a pasta das tarefas chegar, a página mostra **+ Nova tarefa** e um aviso para sincronizar. A página Notas não lista as notas da pasta das tarefas (elas ficam na página Tarefas).
- **Manchetes no Almanaque (7.0.5)**: com grupos de notícias escolhidos (plugin RSS Reader), o Almanaque mostra, depois da agenda, as 3 manchetes mais novas desses grupos, cada uma em até 2 linhas, com o feed e a hora em letra pequena (na tela de descanso e no painel). Vêm das notícias já guardadas: no bloqueio, só o que está na memória, sem rede nem disco. Um toque abre a notícia. Liga e desliga em **Ajustes** da página Hoje (**Almanaque › Manchetes das notícias**) ou da página Notícias (**Manchetes no Almanaque**); de início, ligada. Quando falta altura, as manchetes saem antes da agenda, e o grifo sai antes delas.
- **Almanaque dinâmico (7.0.6)**: a ficha do Almanaque muda com a hora e põe primeiro o que importa agora. **Sol**: antes de nascer, a hora e quanto falta; de dia, a hora do pôr, quanto falta e se os dias estão crescendo ou encurtando (pela previsão de amanhã); depois do pôr, a hora em que se pôs e a de amanhã. **Lua**: a fase e quantos dias faltam para a próxima cheia ou nova; sobe à noite e nos dias de lua cheia e nova (de dia fica por último). **Estação**: sobe na semana da troca e no primeiro dia. **Feriado**: hoje e amanhã vêm primeiro; na mesma semana, com o dia da semana. Tudo é conta: no bloqueio, nada de rede nem disco. Cada linha liga e desliga em **Ajustes** da página Hoje, grupo **Almanaque** (Sol, Lua, Estação do ano, Próximo feriado, Manchetes das notícias); trocar de modo não muda essas escolhas.
- **Markdown nas janelas (7.0.6)**: a janela de uma tarefa do TaskNotes mostra o texto da nota, e a descrição de uma tarefa do Mindwtr, a da nota (página Notas) e a do navegador do cofre vêm com o Markdown desenhado: títulos (#, ##, ###), listas com recuo (-, *, 1.), caixas de seleção (- [ ] e - [x]), citações (>) e avisos do Obsidian (> [!nota]), blocos de código, linhas (---) e tabelas simples. Links, [[ligações|apelidos]], negrito, itálico, realces, comentários (%%…%%) e ids de bloco viram texto limpo. Imagens não são mostradas.
- **Pastas do Koofr (7.0.6)**: servidores como o Koofr marcam as pastas com `<D:collection xmlns:D="DAV:"/>`; o Repouso reconhece essa forma, a simples, o tipo "httpd/unix-directory" e a barra no fim do endereço. Antes, as pastas viravam "arquivos que não são notas" e a sincronização não entrava nelas (nem na `.obsidian` e na pasta do TaskNotes). Se a configuração do TaskNotes chega na sincronização apontando outra pasta de tarefas, uma segunda rodada busca as tarefas na mesma hora.
- **Estabilidade (7.0.7)**: no bloqueio, o Repouso não grava nada no disco (agendas novas e o consumo do painel ficam para depois de acordar). Se o Wi-Fi cai no meio da atualização automática, as etapas seguintes esperam a próxima vez, e as notícias em segundo plano param também ao bloquear. Com a rede falhando em despertares seguidos, a atualização automática espera 15 min, 30 min, 1 h e no máximo 2 h; a primeira resposta do servidor zera a espera, e o toque longo atualiza na hora.
- **Limpeza automática das notícias (7.1)**: no máximo 20 notícias por feed e nada com mais de 14 dias (as 3 mais novas de cada feed sempre ficam). Textos completos sem notícia, restos de gravações e marcas de "lida" de notícias que saíram são apagados: a cada busca e, sem rede, uma vez por dia com o Kindle acordado. Em **Ajustes** da página Notícias, grupo **Limpeza automática**, um toque troca o limite (10, 20, 40) e a idade (7, 14, 30 dias ou nunca). As notícias salvas no Obsidian não entram na limpeza.
- **Rascunho automático (7.1)**: em Anotar e Editar, o texto vai para um rascunho local 3 segundos depois de parar de digitar (pasta `repouso-rascunhos` nas configurações do KOReader, fora do cofre, sem sincronizar). Ao abrir a mesma nota, o rascunho volta com o aviso. **Salvar** grava a nota e apaga o rascunho; **Fechar** guarda o rascunho; **Descartar** (no editor, quando há rascunho) volta ao texto salvo. Rascunhos com mais de 30 dias somem. No bloqueio, nada é gravado.
- **Salvar e nova e barra de Markdown (7.1)**: em Anotar, **Salvar e nova** grava e abre outra anotação em branco. Nos dois editores, a primeira linha de botões insere negrito (`****`), itálico (`__`), título (`## `), lista (`- `), caixa de tarefa (`- [ ] `) e ligação (`[[]]`).
- **Jornal do dia (7.1)**: botão na janela Notícias. As notícias mostradas (até 40, mais novas primeiro) num HTML com índice, aberto no leitor do KOReader. Usa o texto completo guardado ou o resumo do feed; sem rede. Um arquivo por dia em `.cache/jornal` (o de outro dia sai).
- **Só baixa o que mudou (7.1)**: agendas e feeds mandam o ETag e o Last-Modified da resposta anterior; com "304, não mudou", o Repouso usa o que já tem (sem regravar o arquivo). Sem a cópia guardada, pede o arquivo inteiro.
- **Carimbos gravados juntos e relógio do painel (7.1)**: os horários da última busca e da última verificação vão para o disco juntos, minutos depois (ou ao sair do KOReader). Em **Ajustes** da página Hoje, **Relógio do painel** troca entre 1, 5 e 15 minutos (com a economia de bateria, no mínimo 5).
- **Excluir pelo navegador do cofre (7.1)**: na nota aberta no navegador, **Excluir** (com confirmação) manda a exclusão ao servidor na hora e, se a nota tem cópia no Kindle, apaga a cópia e a tira do registro da sincronização. Com o servidor recusando (senha, permissão), nada muda no Kindle. Pastas não são excluídas por aqui.
- **Excluir uma nota (7.0.4)**: na janela da nota (**Excluir**) ou no editor que abre ao tocar no texto da página Notas. O Repouso pergunta antes. A nota sai do Kindle na hora e, com servidor, do servidor na próxima sincronização; se ela mudou no Obsidian nesse meio-tempo, a versão de lá volta (nada se perde). Sem rede, a exclusão espera a próxima sincronização.
- **Navegar no cofre (7.0.2)**: com o servidor WebDAV escolhido, **Cofre ›** na página Notas (ou **Navegar no cofre** nos Ajustes da página e no menu do cofre) abre o cofre inteiro no servidor, pasta por pasta, como o navegador do Armazenamento em nuvem do KOReader: as pastas primeiro, depois as notas (com o tamanho); pastas ocultas (.obsidian, .trash) e arquivos que não são notas ficam de fora (estes só contados). Toque numa pasta para entrar, em **‹ Acima** para voltar e numa nota para ler o texto que está no servidor. Se a nota também tem cópia no Kindle, **Na página Notas** a mostra na área de leitura. Precisa do Wi-Fi e é só leitura: nada é gravado no servidor nem no Kindle.
- **Correções**: no menu em inglês e espanhol, "(agora …)" do Automático ficava em português.

## Grupos de tarefas no painel (6.6.8)
- **Ajustes do painel › Tarefas na página Hoje** (só com o Mindwtr configurado): Foco, Para hoje, Caixa de entrada, Próximas ações e Próximos prazos. O ajuste `panel_task_groups_hidden` vale só no painel: tarefas em destaque, tarefas no lugar da agenda e tarefas ao lado do clima. A página Tarefas e a tela de descanso mostram todos os grupos. Com todos os grupos escondidos, o destaque não mostra "Nada pendente para hoje" e a agenda ocupa o espaço. As linhas ficam apagadas com **Tarefas** desmarcada.
- **Painel com as tarefas em destaque** respeita **Tarefas** desmarcada em "O que aparece no painel" e aparece também na janela de Ajustes.

## Janela Ajustes do painel (6.6.7)
- **Aba Ajustes**: abre a janela **Ajustes do painel** (paginada, como as outras janelas). Em **O que aparece no painel**, as seções da lista **O que aparece no painel** (sem as que só existem na tela de descanso); as que dependem de algo não configurado aparecem apagadas e não respondem ao toque. Em **Painel**: **Sua leitura no painel** (alterna barras e cartões), **Fechar com um toque fora das áreas** e **Resumo da manhã**. Cada toque grava, redesenha o painel e reabre a janela na mesma página. **Mais ajustes…** abre o menu completo do Repouso (o da 6.6.6); **Fechar** redesenha o painel.
- **Atualização parcial do relógio**: a assinatura da montagem inclui um contador de ajustes gravados. Depois de qualquer mudança de configuração, a próxima atualização é da tela toda (sem piscar), não só da faixa do relógio.

## Ao lado da capa, Ajustes no painel e Hora de ler (6.6.6)
- **Ao lado da capa** (modelo Leitura), depois da porcentagem: Capítulo, Neste livro (com as estatísticas), a linha das próximas horas, a do primeiro compromisso de amanhã (fora da Hora de ler) e o último grifo do livro (ou o trecho do dia). Cada parte só entra se couber inteira na altura da capa.
- **Capítulo com o livro fechado**: ao fechar o livro e no preparo da leitura, o Repouso guarda (na memória) o título do capítulo, a página e quanto falta. Fora do livro, vale se o livro for o mesmo e a página diferir em até 2; o que falta acompanha a página. Depois de reiniciar o KOReader, só volta depois de abrir o livro de novo.
- **Último grifo**: o grifo com a data mais recente (`datetime_updated` ou `datetime`) entre as anotações do livro, lido da memória do leitor ao fechar o livro; fora do livro, do `.sdr` no preparo do bloqueio (uma vez por livro, ou de hora em hora). No bloqueio nada é lido do disco. Segue a opção **Trecho grifado do dia** da lista da tela de descanso.
- **Próximas horas**: da previsão por hora já guardada; "Esta noite" das 17 às 5 h, "Próximas horas" no resto do dia; a temperatura da hora atual e a de daqui a 6 horas, e a primeira hora com chuva provável (50% ou mais) ou "sem chuva".
- **Amanhã**: o mesmo texto da opção "Amanhã" das noites (de manhã, o primeiro compromisso de hoje). Os 2 dias da agenda são preparados antes do bloqueio também quando o modelo Leitura está em uso.
- **Hora de ler** vale só na tela de descanso.
- **Aba Ajustes** (com as Páginas ligadas): o menu do Repouso (o mesmo de Ferramentas, sem "Abrir o painel") numa janela por cima do painel. Ao fechar, o painel é redesenhado e ignora o toque repetido, como depois das outras janelas.
- **Atualização**: os toques ficam ignorados (`setIgnoreTouchInput`) do início do download até 1 s depois do fim, com uma segunda liberação em 5 s por segurança.

## Barras no painel e trecho ao lado da capa (6.6.5)
- **Sua leitura no painel** (**Tela e aparência › Painel**): **Barras da semana** (de início) ou **Cartões**. As barras usam até 5% da altura da tela e, sem os números grandes, deixam o tempo de hoje, a sequência e a meta numa linha só, à direita do rótulo. O toque nas barras abre a Leitura da semana, como no modelo Leitura.
- **Estatísticas de leitura** começam desmarcadas na lista da tela de descanso. A conversão de configurações (versão 10) desmarca o item uma vez para quem já usava; depois disso vale o que você marcar. Sem elas, a tela de descanso também não mostra o tempo para terminar o livro nem o tempo lido nele (vêm do mesmo banco).
- **Trecho do dia ao lado da capa** (modelo Leitura, também na Hora de ler): depois de Capítulo e Neste livro, o trecho entra na coluna ao lado da capa se couberem o rótulo e duas linhas; usa até 8 linhas (ou mais, se você escolheu mais em **Tamanho do trecho**) e termina com "…" se não couber. O trecho ao lado da capa não aparece de novo no pé da tela.

## Leitura: próximas leituras e sem estatísticas (6.6.4)
- Em **Próximas leituras** (sem personagens do X-Ray), cada livro em uma linha usa a largura toda para o título; o autor entra no que sobra, em palavras inteiras, ou não entra. O nome de um personagem continua limitado a 45% da linha.
- Sem as estatísticas (desligadas em **Seções e widgets**), a capa do livro aberto pode ir até metade da altura (com elas, 36%), sempre até 44% da largura.

## Capa do modelo Leitura (6.6.3)
- Ao lado da capa, **Capítulo** e **Neste livro** só entram se couberem inteiros na altura dela (medidos com a letra de verdade, não por estimativa). O bloco do livro mede a coluna depois de incluir essas linhas; antes, a medida guardada pelo KOReader não as contava, e o bloco era centralizado por cima do clima.

## Fechar o painel, modelo da nota e Anotar (6.6.2)
- **Fechar o painel**: com as **Páginas** ligadas, a última aba é **Fechar** (ícone de × num círculo). Um toque fora das áreas não fecha o painel; o registro anota `painel: fora das áreas (não fecha; use Fechar)`. **Tela e aparência › Painel › Fechar com um toque fora das áreas** (desligado) volta ao jeito antigo. Sem as Páginas, o toque fora fecha, como sempre. As abas e o Fechar funcionam mesmo com **toques nas áreas** desligados. O botão Voltar (nos aparelhos que têm) continua fechando.
- **Modelo da nota**: cada anotação é `- 18:40 · texto` (as outras linhas do texto recuadas, no mesmo item), embaixo do título do dia `## 14/12/2026 · segunda`. O título entra quando o último título `##` da nota não é o de hoje; numa nota com mais de 512 KB, o Repouso lê só os últimos 4 KB para saber. Os dias da semana são em português, sem depender do idioma do Kindle.
- **Nota nova**: começa com as propriedades `criada: AAAA-MM-DD`, `origem: Kindle` e `tags: [kindle]` (em forma de lista, como o Obsidian grava) e o título `# Nome`. No Kindle as propriedades não aparecem.
- **Anotar**: na tela inteira, com os botões de rolar, como o **Editar**. Em cima, as últimas 5 linhas com texto da nota (ou "A nota está vazia: esta será a primeira anotação.").
- **Corpo na lista**: com uma pasta, cada nota mostra até 600 caracteres do começo do texto (sem as propriedades e sem o título igual ao nome da nota): a mais recente com até 6 linhas, as outras com até 2, com "…" quando há mais. Só o começo de cada nota (3 KB) é lido para a lista.

## Anotações do Obsidian e página Notas (6.6.1)
- **Página Notas** (entre Tarefas e Notícias, com as **Páginas** do painel ligadas): em cima, **+ Anotar** (uma nota só) ou **+ Nova nota** (uma pasta) e, com servidor, **Sincronizar**; embaixo do servidor e da hora da última sincronização, a nota ou as notas recentes; no pé da página, **Dos seus plugins** (X-Ray, Page Scrubber e Para ler depois, uma linha cada; o toque abre a janela deles). Desde a 7.2, essa seção não fica mais na página Notas.
- **Escolher o que sincronizar**: **Avançado › Cofre do Obsidian › Sincronizar com WebDAV**. Na lista de pastas aparecem as subpastas e as notas (`.md`) da pasta aberta: **Usar a pasta inteira** sincroniza a pasta e as subpastas; **Só a nota: Kindle.md** sincroniza só aquela nota (o resto da pasta fica no servidor e nem é listado de novo). Em **Digitar caminho…**, um caminho terminado em `.md` escolhe uma nota. Notas com nomes que o Kindle não aceita (`: * ? " < > |`) não aparecem na lista.
- **Uma nota só**: a página mostra o fim da nota, onde ficam as anotações mais recentes (com "…" quando há mais em cima). **+ Anotar** abre o teclado na tela inteira (6.6.2); **Salvar** acrescenta `- 18:40 · texto` no fim, embaixo do título do dia (veja a seção da 6.6.2; na 6.6.1 era `- 14/12 18:40 · texto`). Se a nota ainda não existe, ela é criada no Kindle e sobe na sincronização. Tocar no texto abre a janela da nota na última página, com **Anotar**, **Editar** (o texto inteiro no teclado, para notas de até 48 KB) e **Fechar**; depois de anotar ou editar, a janela volta já com a mudança.
- **Uma pasta**: as 12 notas mais recentes (pela data do arquivo), com a hora (hoje) ou o dia e o corpo da nota (6.6.2; antes, só a primeira linha), sem as propriedades do começo e sem Markdown. **+ Nova nota** pede o título e cria `Título.md` na pasta (sem apagar uma que já existe: `Título 2.md`).
- **Nos dois sentidos**: cada gravação no Kindle é inteira ou nada (arquivo ao lado e troca de nome). Com o Wi-Fi ligado, a sincronização roda logo depois, em segundo plano e uma de cada vez (anotou durante uma sincronização: outra rodada depois dela). Sem Wi-Fi, a mudança sobe na próxima sincronização. Mudanças feitas no Obsidian descem nas atualizações (no automático, no máximo uma vez por hora) ou no **Sincronizar** da página. A regra de conflito é a da 6.6: as duas versões ficam.
- **Sem servidor**: com só a **Pasta no Kindle** escolhida (um cofre copiado por outro meio), a página funciona igual, só no Kindle.
- **Fechar uma janela**: (com o toque fora desligado na 6.6.2, isto vale para quem o ligou de novo) o painel ignora toques no primeiro segundo depois de uma janela do Repouso ou de uma caixa de texto fechar (meio segundo para um toque numa área), para um toque repetido não fechar o painel. O registro anota, por exemplo, `painel: fechado (toque fora das áreas, 1,8 s depois de fechar uma janela (botão Fechar))`.
- **Atualização**: arquivos iguais aos instalados não são regravados; os que mudam vão para o cartão antes da troca de nome (o mesmo recurso que o KOReader usa nas configurações dele), sem chamar comandos do sistema.

## Cofre do Obsidian, X-Ray, Page Scrubber e menu mais curto (6.6)

- **Cofre do Obsidian pelo WebDAV.** Em **Avançado › Cofre do Obsidian**:
  - **Pasta no Kindle**: onde fica a cópia do cofre. Sem escolha, a sincronização sugere `Obsidian` na pasta inicial do KOReader.
  - **Sincronizar com WebDAV**: escolha um servidor do **Armazenamento em nuvem** do KOReader e navegue até a pasta do cofre (toque longo: parar de sincronizar; a cópia fica no Kindle).
  - **Sincronizar agora**: liga o Wi-Fi e sincroniza já; entre parênteses, a última vez e o resultado ("hoje 10:32 · 2 notas baixadas").
- **Koofr.** No KOReader, **Ferramentas › Armazenamento em nuvem › + › WebDAV**: endereço `https://app.koofr.net/dav/Koofr`, o e-mail da conta e uma **senha de app** (no Koofr: Preferências › Senhas › Gerar senha). Depois, **Repouso › Avançado › Cofre do Obsidian › Sincronizar com WebDAV** e escolha a pasta do cofre (ex.: `/Obsidian`).
- **Como sincroniza.**
  - O servidor é listado pasta por pasta (PROPFIND).
  - O que mudou lá (pela ETag) desce para o Kindle; o que mudou no Kindle (pela data e pelo tamanho) sobe.
  - Mudou dos dois lados desde a última vez: a versão do servidor fica no lugar e a do Kindle fica ao lado, como `nota (Kindle).md`, nos dois lados.
  - Na primeira vez, notas iguais nos dois lados só são anotadas; diferentes ficam como conflito.
  - Apagada no servidor e intocada no Kindle, a nota sai do Kindle. Apagada no Kindle, volta do servidor. **O Kindle nunca apaga nada no servidor.**
  - Entram só as notas `.md` (até 2 MB) e `.obsidian/daily-notes.json`. Ficam de fora as pastas ocultas (`.trash`, `.git`), as imagens e os nomes com `: ? * " < > |`, que o cartão do Kindle não aceita.
  - Limites: 3.000 arquivos e 400 pastas. Uma primeira cópia grande para em 4 minutos e continua na próxima; o estado é gravado a cada 25 arquivos.
- **Quando roda.** Com o **Atualizar** do painel e com a atualização automática (no máximo uma vez por hora), sempre no processo separado, nunca no bloqueio. O estado fica em `repouso/obsidian-sync.lua`. Usuário e senha são lidos do Armazenamento em nuvem na hora; não vão para as configurações do Repouso nem para o arquivo exportado.
- **Notícias salvas no cofre.** Com a sincronização ligada e sem uma pasta escolhida em **Pasta das notícias salvas**, as notícias salvas vão para `Para ler depois` dentro do cofre e sobem para o servidor.
- **X-Ray.** O Repouso reconhece o X-Ray original (`xray`) e a versão offline (`offlinexray`). Na janela **Dos seus plugins**, a parte **Personagens · X-Ray** mostra os do capítulo ou o que falta (abrir o livro, gerar a análise, atualizar o X-Ray); o botão **X-Ray** abre a lista de personagens do próprio plugin.
- **Page Scrubber.** **Estudar** entrega o pedido direto ao leitor (abrindo o livro, se preciso). A parte **Revisar grifos** diz se há cartões para hoje, se está em dia, se o livro não tem grifos ou se o modo Estudo está desligado (e onde ligar).
- **Painel e SimpleUI.** Ao abrir um livro, o Estudo, o X-Ray ou o Resumo (IA), o painel sai com a marca de "fechamento de propósito" do SimpleUI, e a tela inicial não volta por cima. O registro anota o motivo de cada fechamento do painel.
- **Desbloqueio.** O padrão de **Ao acordar** é **Fechar na hora**. A janela para tocar num item (5, 8 ou 15 s) continua opcional; os 8 s que eram o padrão viram "na hora".
- **Estação do ano.** No Almanaque, a estação de agora e quantos dias faltam para a próxima (equinócios e solstícios: 20/3, 21/6, 22/9 e 21/12), pelo hemisfério da latitude do clima. Sem cidade definida, a linha não aparece. Liga e desliga em **Opções dos modelos › Almanaque: estação do ano**.
- **Fora de um livro.** Nos modelos Leitura e Almanaque, sem livro aberto, o espaço dos personagens mostra até 3 **próximas leituras** (a lista "Quero ler" ou as sugestões).
- **Menu mais curto.** Saíram a combinação sugerida de modelos, os temas repetidos em Aparência, Ver tarefas e Ver previsão do tempo repetidos, Notícias salvas em Ver agora e três ajustes técnicos de Testes e diagnóstico (os padrões continuam).

## Dos seus plugins e ações rápidas (6.5)

- **Ações rápidas do SimpleUI.** No SimpleUI 3.x, cada ação do Repouso usa um símbolo da mesma fonte de ícones que o SimpleUI usa nos atalhos dele (traço fino, mesmo tamanho): Repouso (o leitor), Agenda (calendário), Clima (sol e nuvem), Notícias (RSS), Tarefas (lista), Nova tarefa (+), Leitura (barras) e Livro atual (óculos). Se você trocou o ícone de uma ação no SimpleUI, vale o seu. Nas versões que não aceitam esses símbolos, ficam os ícones em SVG da pasta `icons`.
- **A linha "Dos seus plugins".** No painel, embaixo da data, aparece só quando há algo: grifos para revisar, tarefas abertas na nota de hoje e notícias salvas. Se não cabe inteira, fica a forma curta. O toque abre a janela **Dos seus plugins** (também em **Ver agora**). Desligue em **Seções e widgets › O que aparece no painel › Dos seus plugins**.
- **Page Scrubber.** Com o modo Estudo do Page Scrubber ligado (em todos os livros ou numa pasta), o Repouso conta os grifos e notas do livro em leitura que o Estudo mostraria hoje: os que nunca foram estudados e os que venceram. Ele lê o arquivo `srs_review_data.lua` que o Page Scrubber grava na pasta `.sdr` do livro e os grifos do livro, sem alterar nada. **Estudar** abre o livro (se preciso) e o Estudo do Page Scrubber.
- **Obsidian.** Em **Avançado › Cofre do Obsidian › Pasta no Kindle** (6.6; antes em Ver agora), escolha a pasta do cofre no Kindle (toque longo: nenhuma). O Repouso procura a nota de hoje onde as **Notas diárias** do Obsidian a criam (pasta e formato em `.obsidian/daily-notes.json`; sem esse arquivo, `AAAA-MM-DD.md` na raiz do cofre). Mostra as tarefas `- [ ]` e `- [/]` ainda abertas (até 12), sem as datas e prioridades do plugin Tasks e com os links `[[...]]` como texto, e quantas já foram feitas. A nota do dia é só lida; para sincronizar o cofre com um servidor, veja a seção da 6.6.
- **Quando lê.** Só no painel (nunca no bloqueio), no máximo a cada 5 minutos; a janela sempre lê na hora.
- **Avisos curtos.** Confirmações curtas aparecem no alto da tela e somem sozinhas (a Notificação do KOReader, sempre visível). Textos longos e erros continuam na janela de aviso.
- **Notas salvas.** Ao salvar uma notícia, os parágrafos que o Obsidian leria como Markdown (título, citação, lista, link interno ou comentário) são escapados com `\`; ao reler a nota no Kindle, o texto volta como era.

## Unidade visual, notícias e janelas (6.4)

- **Barra de status única.** Todos os modelos da tela de descanso têm a mesma barra em cima: o lembrete do próximo evento (ou nada) à esquerda e, à direita, o nome do modelo em letra discreta e a bateria. Abaixo de 20% a barra fica preta, em qualquer modelo. A meta e os números de leitura só aparecem na barra da Completa; a Leitura e o Almanaque já os mostram no corpo.
- **Hora do bloqueio.** "bloqueado às 21:47", só a data ou o relógio grande (**Tela de descanso › Hora do bloqueio**) valem igual para todos os modelos, com o mesmo tamanho de letra.
- **Página Notícias do painel.** No alto, quantas são novas e a hora da última atualização. A primeira não lida vem em destaque, com o título maior e a linha fina; as outras vêm por dia (HOJE, ONTEM, a data), com ✓ nas lidas. No fim, **Todas as notícias ›** abre a janela.
- **Janela das Notícias.** O subtítulo conta as novas ("3 novas", "todas lidas"). **Lidas ✓** marca todas as manchetes da lista como lidas, numa gravação só. O Repouso lembra até 300 notícias lidas (antes 50).
- **Rede fraca.** Quando o Repouso percebe que a rede está ruim (o mesmo aviso que evita travar o painel), a notícia abre na hora com o resumo; **Completo** força a tentativa, com até 12 segundos.
- **Janelas.** Com uma página só, a linha "‹ 1 / 1 ›" some e o espaço fica para o conteúdo; com mais páginas ela aparece como antes. O subtítulo do Clima, das Tarefas e das Notícias diz "atualizado 21:10" (hoje) ou "atualizado 10/12 21:10".
- **Ícone das ações rápidas.** O ícone do Repouso no SimpleUI foi redesenhado no mesmo traço dos outros (Agenda, Clima, Notícias...): o leitor com o relógio, sem detalhes miúdos, legível também em tamanho pequeno.

## Opções unificadas, Almanaque e Capa (6.3)

- **As listas são o único interruptor.** **Seções e widgets › O que aparece no painel** e **O que aparece na tela de descanso** ligam e desligam cada seção, em todos os modelos. Marcar um item numa lista liga a seção (se estava desligada, a outra tela continua sem); desmarcar nas duas telas desliga de vez, e o Repouso para de baixar ou preparar os dados dela. Um item cinza precisa de outra coisa: Faixa da semana, da Agenda; Tarefas do dia, de **Agenda e tarefas › Resumo de hoje sob a data**; Cartões de leitura, das Estatísticas; Meta da semana, da meta diária; Meta do ano, de uma meta.
- **Itens de uma tela só**: **Personagens do capítulo (X-Ray)** só na lista da tela de descanso (ligado de início, em todos os modelos, inclusive o Almanaque); **Cartões de leitura** só na do painel.
- **O que saiu do menu**, e onde ficou:
  - Mostrar clima, Faixa da semana sob a data, Mostrar no resumo de hoje (tarefas), Mostrar agenda, livros, trecho, estatísticas, cartões e personagens → as duas listas.
  - Tamanho do trecho, Livro e autor, De onde vem o grifo e Trocar o grifo a cada bloqueio → **Seções e widgets › Grifo do dia**.
  - Tela calma → desmarque Estatísticas, Meta da semana, Meta do ano e Tarefas do dia na lista da tela de descanso.
  - À noite, só livro e leitura → **Modelo › Mudar o modelo conforme a hora**, com a Leitura na noite e na madrugada; o compromisso de amanhã ficou em **Opções dos modelos**.
  - Clima numa linha → o Clima marcado na lista da tela de descanso já põe a linha na Leitura, Capa, Mínima e Grifo do dia.
  - Capa em tela cheia → a Capa agora é sempre grande.
  - Almanaque: clima, agenda e grifo → as listas; ficaram só o sol, a lua e o feriado em **Opções dos modelos**.
- **Migração**: na primeira abertura da 6.3, as escolhas antigas são convertidas uma vez (configurações versão 8). A Tela calma vira os itens desmarcados (e os dias de bateria desligados); "À noite, só livro e leitura" vira o modelo por horário (sem mudar as faixas que você já tinha escolhido); quem usa o modelo Leitura continua com os personagens.
- **Almanaque**: à direita da data, a **capa pequena do livro em leitura** (a altura do bloco da data) com a barra de progresso; um toque abre o livro. Sem livro em leitura, ou com Livros desmarcado na lista, a data ocupa a largura. A ficha ganhou **PREVISÃO** (os 3 dias seguintes, com máxima e mínima), e depois dela vêm a agenda, os **personagens** e o grifo. Os blocos entram enquanto cabem, nessa ordem; o espaço que sobra é repartido entre as linhas divisórias (até o dobro do espaço normal), e o resto fica embaixo.
- **Capa**: sem a barra de cima; a capa ocupa a altura que as linhas de baixo deixam (cerca de 415×620 na tela de 600×800, antes ~320×480), com a barra de progresso da largura da capa, "Título — Autor" em negrito e uma linha com a porcentagem, o tempo para terminar e "bloqueado às" (a bateria só abaixo de 20%). O clima e o compromisso de amanhã, quando ligados, entram embaixo e a capa encolhe um pouco.
- **O que muda para quem usava**: com as Estatísticas desmarcadas na tela de descanso, o modelo Leitura fica sem as barras (os personagens e o grifo ocupam o lugar). Com o Clima marcado na tela de descanso, a linha do clima aparece nos modelos simples. Os personagens vêm ligados de início; desmarque-os na lista para não preparar a lista do X-Ray.

## Menos produtividade, mais informação (6.2)

*Na 6.3, as opções de clima, agenda e grifo do Almanaque, a Capa em tela cheia e o Clima numa linha deram lugar às listas de Seções e widgets; veja "Opções unificadas, Almanaque e Capa (6.3)".*

- **Almanaque** (**Tela de descanso › Modelo › Almanaque**; também por horário): o dia da semana grande, a data com o ano e a hora do bloqueio (ou o relógio, conforme **Hora na tela de descanso**). Embaixo, uma ficha: **CLIMA** (agora, a descrição, a máxima e a mínima e a próxima chuva), **SOL** (nascer, pôr e horas de sol, da previsão do tempo), **LUA** (fase e quantos dias faltam para a cheia ou a nova; calculada no Kindle, com erro de poucas horas), **FERIADO** (o próximo nos 60 dias seguintes: os da agenda, com o `feriados.txt`, ou os nacionais e estaduais calculados). Depois, os compromissos de hoje (sem nada, os de amanhã; "Agenda livre hoje" sem nenhum) e, se sobrar espaço, o grifo. A barra de cima mostra a bateria, sem meta nem sequência. **Opções dos modelos › Almanaque: o que mostrar** liga e desliga cada linha.
- **Opções dos modelos** (**Tela de descanso › Opções dos modelos**), uma para cada ideia, juntando as parecidas:
  - **Clima numa linha (Leitura, Capa, Mínima e Grifo)**: ícone pequeno, temperatura, céu, máxima e mínima, embaixo da data. Lê a previsão já baixada, mesmo com o clima escondido na tela completa (só não aparece no modo viagem e no horário da noite).
  - **Agenda em destaque (Mínima e Almanaque)**: os 2 próximos compromissos em letra grande, a hora em cima e o título embaixo. Desligada, a Mínima mostra o próximo compromisso numa linha e o Almanaque até 3.
  - **Capa em tela cheia (modelo Capa)**: sem a barra de cima, o título e o tempo para terminar; a capa do tamanho da tela e uma linha embaixo com a hora, a porcentagem e o clima (com a linha do clima ligada). Com as capas desligadas, a Capa de sempre.
  - **Trocar o grifo a cada bloqueio**: quando o Kindle acorda, o próximo trecho da lista do dia (até 60 trechos, com o livro e o autor, preparados junto com o grifo do dia) entra no lugar; o bloqueio seguinte já mostra o novo. Vale no modelo Grifo do dia, no Almanaque, no Leitura e no trecho do dia. Com a **Tela calma**, o grifo ocupa o lugar das estatísticas no modelo Leitura.
- **Capas maiores**: na tela de descanso completa, a parte dos livros ganhou altura (de 53% para 60% do meio da tela), e as capas cresceram cerca de um terço. A agenda mostra uma linha a menos quando está cheia. O painel não muda.
- **Estabilidade**: nada disso abre arquivos ou usa a rede na hora de bloquear. A lua, o sol e os feriados são contas; o módulo de feriados e a lista de grifos ficam prontos no preparo do bloqueio; a troca do grifo ao acordar só mexe na memória.

## Rumo à 6.0 (concluído)

Da 5.8 até a 6.0, o foco foi conviver com os outros plugins e nunca travar o Kindle a ponto de precisar de um reinício manual:

- **5.8**: o lipc-probe em segundo plano, a disputa limitada pela tela de descanso e a capa do livro aberto preparada à parte.
- **5.9**: downloads num processo separado, nome próprio do plugin (`repouso_main`), eventos compartilhados nunca consumidos e testes de convivência com SimpleUI e um plugin por cima da tela de descanso.
- **6.0**: o bloqueio só lê o retrato pronto; notícias e fila do Mindwtr no processo separado; configurações convertidas uma vez; menu mais enxuto; teste com o X-Ray simulado.

Depois da 6.0: correções vindas do uso (Diagnóstico, registro e crash.log), sempre com um teste que impeça a volta do problema.
