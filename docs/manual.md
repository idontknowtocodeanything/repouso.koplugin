# Repouso — manual

Plugin para KOReader, pensado para o **Kindle Basic 3** (8ª geração, 600×800, 167 ppi). Este manual é organizado por tarefa: comece pelos primeiros passos e vá direto ao assunto que quer resolver. O que mudou em cada versão fica em [NOVIDADES.md](../NOVIDADES.md) e, para as versões antigas, em [historico.md](historico.md).

> **Nome do plugin: `repouso.koplugin`.** Até a versão 1.x ele se chamava `dashboard.koplugin`. A loja de plugins identifica os plugins pelo nome da pasta e confundia o antigo com outro `dashboard.koplugin` (de outro autor). Veja [Atualizando da versão `dashboard.koplugin`](#atualizando-da-versão-dashboardkoplugin).

**Sumário**

1. [Primeiros passos](#1-primeiros-passos)
2. [Tela de descanso](#2-tela-de-descanso)
3. [Painel](#3-painel) (Hoje, Semana, Tarefas, Notas, Notícias)
4. [Agenda](#4-agenda)
5. [Tarefas (Mindwtr e TaskNotes)](#5-tarefas-mindwtr-e-tasknotes)
6. [Notas e cofre do Obsidian](#6-notas-e-cofre-do-obsidian)
7. [Notícias](#7-notícias)
8. [Bateria e rede](#8-bateria-e-rede)
9. [Problemas e diagnóstico](#9-problemas-e-diagnóstico)
10. [Apêndice: arquivos, testes e API](#10-apêndice-arquivos-testes-e-api)

---

## 1. Primeiros passos

### Dois usos

| | **Painel** | **Tela de descanso** |
|---|---|---|
| Quando | Você abre: **Repouso › Abrir o painel**, um gesto ou a ação rápida "Repouso" do SimpleUI | Sozinha, quando o Kindle bloqueia (no lugar da imagem do KOReader) |
| Aparelho | Acordado: o relógio anda e a tela se atualiza | Dormindo: a tela fica parada e mostra a hora do bloqueio |
| Toques | Abrem agenda, clima, tarefas, mês, livros; "atualizado 21:10" no canto (ou toque longo) atualiza; toque longo no relógio troca o tema; **CONTINUAR ›** abre o último livro | O primeiro toque desbloqueia; se cair num item, ele abre em seguida |
| Fecha | Pela aba **Fechar** ou abrindo um livro | Ao desbloquear |
| O que aparece | **Repouso › Modelo do painel** | **Repouso › Modelo da tela de descanso** |

O Repouso nunca abre sozinho com o Kindle acordado: o painel só aparece quando você pede. Para não usar a tela de descanso, desligue **Repouso › Usar como tela de descanso** (volta a imagem do KOReader).

![Painel, tema claro](preview-kindle.png) ![Painel, tema escuro](preview-kindle-escuro.png)

### Instalação

**Manualmente (recomendado)**

1. Conecte o Kindle via USB.
2. Copie a pasta `repouso.koplugin` para `koreader/plugins/` (a pasta `tests/` é opcional e pode ser apagada).
3. (Opcional) Copie seus arquivos `.ics` e o `calendarios.txt` para `koreader/repouso/`. A pasta é criada sozinha na primeira execução.
4. Reinicie o KOReader. O menu fica em **Ferramentas › Repouso (dashboard)** (com o SimpleUI, no menu onde ele agrupa os plugins).

**Pela loja de plugins (Storefront)**: abra o **Storefront**, procure por **repouso**, instale `repouso.koplugin` e reinicie o KOReader. O Storefront só oferece atualização quando existe uma *release* no GitHub com a tag da versão (por exemplo `v7.2.0`, igual ao `_meta.lua`). Para não depender disso, o próprio plugin se atualiza.

### Atualizar e voltar atrás

- **Repouso › Atualização e ajuda › Atualizar plugin › Procurar atualização agora** compara a versão instalada com a do GitHub. Se houver versão nova, o item vira **Instalar versão X agora**.
- Antes de atualizar, o aviso mostra as **novidades** de todas as versões depois da instalada, em páginas. As da versão instalada ficam em **Atualização e ajuda › Novidades desta versão**.
- **Avisar quando houver nova versão** (ligado): uma vez por dia, se o Wi-Fi já estiver conectado, o plugin verifica (se falhar, tenta de novo em 2 horas) e mostra um aviso com **Atualizar** e **Depois**. Cada versão é avisada uma vez; o menu continua mostrando "(X disponível)" e o painel mostra **"nova versão X"** em negrito no canto de cima (toque para ver e instalar). Com um livro aberto, o aviso espera você fechar o livro.
- A instalação baixa só os arquivos do plugin, todos do mesmo commit, para uma pasta temporária (`.update`), e só troca os instalados se tudo chegou inteiro. Se o KOReader fechar no meio da troca, a próxima abertura termina o que faltava. Depois, reinicie o KOReader (o plugin pergunta; desde a 7.5 ele nunca reinicia sozinho: **Reiniciar agora** ou **Depois**).
- **Voltar à versão anterior** (**Atualização e ajuda › Atualizar plugin**): a cada atualização, a versão instalada fica guardada em `.anterior`, dentro da pasta do plugin. O item troca as duas de lugar, sem internet, e dá para voltar de novo. Antes de trocar, cada arquivo da cópia é conferido; arquivos que só a versão nova tinha saem da pasta (e continuam guardados).
- Configurações (`koreader/settings/repouso.lua`), calendários, `calendarios.txt` e notícias salvas (`koreader/repouso/`) ficam fora da pasta do plugin e não são tocados.
- Se mesmo assim o KOReader não abrir depois de uma atualização: ligue o Kindle no computador, apague `koreader/plugins/repouso.koplugin` e copie a pasta da versão nova no lugar.

### Atualizando da versão `dashboard.koplugin`

1. **Não use "Atualizar" na loja de plugins** para o antigo `dashboard.koplugin`: isso instala o plugin de outro autor.
2. Apague a pasta `koreader/plugins/dashboard.koplugin` e copie a nova `repouso.koplugin`.
3. Copie à mão `calendarios.txt` e os `.ics` de `koreader/dashboard/` para `koreader/repouso/` (ou instale a 3.10.1 primeiro, que copia sozinha).
4. Gestos que usavam "Dashboard: tela de descanso" precisam ser configurados de novo com **"Repouso: painel"**.

### Configuração guiada

**Repouso › Configuração guiada…** mostra uma lista de passos; toque só nos que você usa: **1. Cidade do clima**, **2. Calendário do Google (URL)**, **3. Tarefas do Mindwtr** e **4. Fonte do clima**. TaskNotes, cofre do Obsidian e notícias se configuram nas seções 5 a 7 deste manual.

### Onde fica cada ajuste

O menu do Repouso (**Ferramentas › Repouso (dashboard)**) tem, nesta ordem:

| Item | Para quê |
|---|---|
| **Abrir o painel** | abre o painel |
| **Modelo do painel** / **Modelo da tela de descanso** | o que aparece em cada tela (veja [Modelos](#modelos-o-que-aparece-em-cada-tela)) |
| **Ver agora** | janelas: agenda, tarefas, previsão do tempo, notícias, bateria, nota do livro, leitura da semana, dos seus plugins |
| **Usar como tela de descanso**, **Economia de bateria**, **Painel aberto**, **Modo viagem**, **Tema** | os essenciais |
| **Configuração guiada…** | primeiros passos |
| **Avançado** | **Agenda e tarefas** (Calendário, Tarefas (Mindwtr), feriados…), **Clima**, **Livros e leitura**, **Notícias**, **Cofre do Obsidian**, **Tela e aparência** |
| **Atualização e ajuda** | atualizar, novidades, ver a tela de descanso agora, testar, registro, relatório, diagnóstico, cópia das configurações |

Os caminhos deste manual que começam por **Agenda e tarefas**, **Clima**, **Livros e leitura**, **Notícias**, **Cofre do Obsidian** ou **Tela e aparência** ficam dentro de **Repouso › Avançado**. No painel, a aba **Ajustes** abre os ajustes da aba que está na tela (veja [Ajustes de cada aba](#ajustes-de-cada-aba)), e **Mais ajustes…** abre o menu completo.

### Kindle Basic 3: observações

- É preciso ter jailbreak e o KOReader instalado (KUAL ou atalho).
- **Kindles com ofertas especiais (propaganda)**: o KOReader não controla a tela de suspensão, e o sistema mostra o anúncio. O painel funciona normalmente; para usar a tela de descanso, remova as ofertas especiais.
- O modo **"desbloquear com gesto"** da proteção de tela do KOReader depende de um widget próprio do KOReader. Com essa opção ativa, o plugin mantém a proteção de tela padrão do KOReader. Use "toque para sair" ou "sem atraso".
- **Data e hora** vêm do relógio do sistema. Se o dia da semana ou a hora aparecerem errados, ajuste o fuso horário e a hora nas configurações do Kindle.
- Varredura de livros: no máximo 400 arquivos e 4 níveis de pastas, para não deixar o Kindle lento ao dormir.

---

## 2. Tela de descanso

**Repouso › Usar como tela de descanso** (ligado de início). Quando o Kindle dorme, a tela de descanso substitui a imagem do KOReader.

> Com o aparelho suspenso, a tela e-ink não é redesenhada: é isso que faz a bateria durar semanas. Por isso a tela de descanso mostra **a hora em que o aparelho dormiu** ("bloqueado às 21:47"), não a hora atual. Para um relógio ao vivo, use o painel.

![Completa](descanso-completa.png) ![Leitura](descanso-leitura.png) ![Capa](descanso-capa.png) ![Almanaque](descanso-almanaque.png)

### Modelos: o que aparece em cada tela

O **modelo** decide de uma vez o que aparece: o modelo, as seções e a ordem. O painel e a tela de descanso têm cada um o seu: **Repouso › Modelo do painel** e **Repouso › Modelo da tela de descanso** (também na janela **Ajustes** da aba Hoje, que mostra os dois).

| Modelo | Tela de descanso | Painel |
|---|---|---|
| **Completo** (padrão) | relógio, clima, agenda, tarefas, livros e o grifo do dia | clima, agenda e semana, tarefas, livros, sua leitura e grifo do dia |
| **Leitura** | o livro aberto (capa, capítulo, último grifo), a noite e amanhã, próximas leituras e personagens | livros em cima, sua leitura em barras, grifo do dia, clima e agenda (sem tarefas) |
| **Agenda** | data, clima e os próximos compromissos em letra grande | tarefas em destaque, agenda e semana, clima (sem livros nem estatísticas) |
| **Almanaque** | data, clima, sol, lua, estação, feriado, agenda do dia, manchetes, grifo e capa | o Almanaque na aba Hoje |
| **Capa** | a capa do livro aberto, grande, com o progresso | a capa grande na aba Hoje |
| **Grifo** | um trecho grifado grande, com a data e o clima | o grifo grande na aba Hoje |
| **Muda com a hora** | muda com a hora (abaixo) | muda com a hora |

**Muda com a hora.** Troca o modelo conforme a parte do dia. De início: madrugada (0 às 5 h) **Grifo**, manhã (5 às 12 h) **Agenda**, tarde (12 às 18 h) **Completo**, noite (18 às 24 h) **Leitura**. Escolha o modelo de cada parte do dia em **Modelo da tela de descanso › Modelo de cada horário** (o painel tem o seu) ou na janela **Ajustes** da aba Hoje. O menu mostra qual vale agora ("Modelo da tela de descanso: Muda com a hora (agora Leitura)"). A troca acontece ao abrir o painel, a cada minuto com ele aberto e antes de bloquear; com o Kindle bloqueado nada é gravado.

Com o modelo vêm também a hora na tela de descanso (data com "bloqueado às", só a data ou relógio grande parado), o resumo de hoje sob a data, o gráfico do clima e o compromisso de amanhã à noite. Para ver menos, escolha um modo mais enxuto (Calmo, Agenda ou Capa): eles não mostram números de leitura.

### Os modelos

Cada modo usa um destes desenhos (o nome do modelo aparece discreto na barra de cima, ao lado da bateria):

- **Completa** (modo Completo): relógio ou data, clima, agenda, tarefas, livros com capas e o grifo do dia, no espaço que sobrar.
- **Leitura** (modo Leitura): o livro em leitura (capa, título, progresso, tempo que falta) e, ao lado da capa, o capítulo, "Neste livro", as próximas horas, o compromisso de amanhã e o último grifo do livro, cada parte só se couber inteira; embaixo, os personagens do capítulo (X-Ray) ou, fora de um livro, as próximas leituras. Sem livro aberto, entra a primeira sugestão ("Próxima leitura").
- **Agenda** (modelo Agenda): o dia da semana grande, a data, "bloqueado às" e os próximos compromissos em letra grande. É a mais rápida de montar.
- **Almanaque** (modo Almanaque): a data com o ano e uma capa pequena do livro em leitura; uma ficha com clima e previsão de 3 dias, **sol**, **lua**, **estação do ano** e **próximo feriado**, que mudam com a hora e põem primeiro o que importa agora; depois a agenda, as 3 manchetes mais novas (com grupos de notícias escolhidos), os personagens e um grifo. Cada linha (Sol, Lua, Estação do ano, Próximo feriado, Manchetes das notícias) liga e desliga em **Ajustes** da aba Hoje, grupo **Almanaque**; trocar de modo não muda essas escolhas. Quando falta altura, as manchetes saem antes da agenda, e o grifo antes delas.
- **Capa** (modelo Capa): a capa do livro em leitura o maior possível (cerca de 415×620 em 600×800), a barra de progresso, título e autor, e uma linha com a porcentagem, o tempo para terminar e "bloqueado às". Sem livro em leitura, usa a primeira sugestão; sem nenhum livro, vira a Mínima.
- **Grifo do dia** (modelo Grifo): um trecho grifado, em letra grande no meio da tela, com a data e a hora do bloqueio em cima e o título e o autor embaixo. A letra diminui até o trecho caber. Sem grifos, mostra a Mínima.

Todos têm a mesma **barra de cima** (o lembrete do próximo evento ou nada à esquerda; à direita, o nome do modelo e a bateria). **Bateria em dias** ("Bateria 86% · ~22 dias", pelo ritmo desde a última recarga, depois de 12 h fora da tomada) liga em **Tela e aparência › Bateria e rodapé**. Abaixo de 10% e fora da tomada, a tela de descanso mostra no alto "Bateria 8% · carregue o Kindle".

**Clima nos modelos (7.4)**: o bloco grande do clima, no alto, fica no painel do **Completo**, do **Agenda** e do **Almanaque**, onde ele ajuda a planejar o dia. **Leitura**, **Capa** e **Grifo** mostram o clima numa linha curta junto da data ("22° · nublado"), sem repetir o bloco. Quem quiser o bloco nesses modelos o liga de novo em **O que aparece › Clima**.

### Grifo do dia

Um grifo seu, sorteado uma vez por dia entre os livros do histórico. Em **Tela e aparência › Grifo do dia**:

- **Grifo do dia vem de**: livros recentes (padrão) ou só o livro atual (sem grifos nele, usa os recentes);
- **Tamanho do trecho** (até 2, 3 ou 4 linhas) e **Livro e autor embaixo do trecho** ("— Título, Autor"; títulos longos perdem o subtítulo);
- **Trocar o grifo a cada bloqueio**: quando o Kindle acorda, o próximo trecho da lista do dia (até 60) entra no lugar.

No painel, toque no grifo para ver o próximo (vale até a meia-noite). O grifo nunca tira lugar da agenda: aparece quando sobra espaço.

### Rodapé e toque ao acordar

- **Rodapé "Bloqueado"** (**Tela e aparência › Bateria e rodapé**, ligado): embaixo da tela de descanso, um cadeado e como voltar ("aperte o botão de ligar", "toque na tela" ou "faça o gesto de saída", conforme *Proteção de tela › Manter a tela de descanso* do KOReader). Separa a tela de descanso do painel, que tem as abas no mesmo lugar. No mesmo submenu dá para subir o rodapé se ele ficar perto demais da borda.
- **Ao acordar** (**Tela e aparência › Toques**; de início, **Fechar na hora**): com 5, 8 ou 15 segundos, a tela do Repouso fica esse tempo depois de acordar; toque num livro, na agenda ou no clima para abri-lo, em outro lugar para voltar ao que estava aberto. Precisa de **Toques na tela** ligado. Com "tocar para sair" ou "manter por N segundos" escolhidos no KOReader, vale o ajuste de lá.

### Tema

Em **Repouso › Tema** (o **Horário escuro** fica no mesmo submenu):

| Tema | Comportamento |
|---|---|
| **Seguir o modo noturno** (padrão) | Claro normalmente, escuro quando o modo noturno do KOReader está ligado (o mesmo que o SimpleUI usa) |
| **Sempre claro** | Claro mesmo com o modo noturno ligado |
| **Sempre escuro** | Escuro mesmo com o modo noturno desligado (bom para a tela de descanso à noite) |
| **Escuro do pôr ao nascer do sol** | Usa o nascer e o pôr do sol da previsão da sua cidade (sem previsão, escurece das 18 h às 6 h) |
| **Escuro em horário fixo** | Escuro entre as horas escolhidas em **Horário escuro** (padrão 21 h às 7 h) |

No escuro, os cinzas são espelhados e as capas mantêm as cores originais. No painel, um toque longo no relógio ou na data troca entre claro e escuro (fixo); o automático volta em **Repouso › Tema**.

### Ver sem bloquear e outras opções

- **Ver a tela de descanso agora** (**Atualização e ajuda**): mostra a tela exatamente como sairia ao bloquear, só com o que já está preparado. Um toque fecha.
- **Modo foco de leitura** (**Livros e leitura › Modo foco de leitura**): no horário escolhido (por exemplo, 20 h às 23 h), a tela de descanso mostra só o relógio, o clima e os livros, sem agenda e sem tarefas, e o alto diz "Hora de ler". O painel não muda. Início e fim na mesma hora não têm efeito.
- **Idioma** (**Tela e aparência › Idioma / Language**): português, inglês ou espanhol; "O do KOReader" segue o idioma do KOReader. As explicações longas do menu continuam em português.
- **Tamanho da letra e do relógio** (**Tela e aparência › Relógio e letra**): pequena, média ou grande, em todos os textos do painel e da tela de descanso. Com letra grande e pouco espaço, os livros aparecem em lista, sem capas.

**Dica (Perfis do KOReader).** Com o plugin Perfis do KOReader, um perfil "Noite" pode juntar, num gesto, o modelo Grifo na tela de descanso, a luz baixa e o Wi-Fi desligado.

---

## 3. Painel

**Repouso › Abrir o painel**, um gesto (`Repouso: painel`) ou a ação rápida **Repouso** do SimpleUI.

### Abas, toques e fechar

- **Abas** (**Tela e aparência › Toques › Páginas no painel (abas embaixo)**, ligado): **Hoje**, **Semana**, **Tarefas**, **Notas** e **Notícias**, depois **Ajustes** e **Fechar**. Deslize para os lados ou toque nos nomes embaixo. Desligado, o painel tem só a aba Hoje, sem os nomes embaixo, e um toque fora das áreas fecha.
- **Fechar**: a última aba fecha o painel. Um toque fora das áreas não fecha (para um toque sem querer não fechar); **Tela e aparência › Toques › Fechar o painel com um toque fora das áreas** volta ao jeito antigo. O botão Voltar (nos aparelhos que têm) continua fechando.
- **Toques** (**Tela e aparência › Toques › Toques na tela**; desligado, qualquer toque só fecha): **livro** abre o livro; **agenda** abre a janela da agenda (14 dias); **clima** abre a previsão completa; **relógio, data ou faixa da semana** abrem o **mês inteiro**. As abas, o Fechar e os botões da aba Notas respondem mesmo com os toques desligados.
- **Toque longo**: num livro, abre os detalhes do livro; no relógio, troca o tema; em outro lugar, atualiza calendários, clima, tarefas e sugestões (liga o Wi-Fi se preciso).
- **Janelas** no estilo do SimpleUI: cantos arredondados, título em negrito, botões no rodapé, "×" para fechar; um toque fora também fecha. Quando o conteúdo não cabe, use **‹ ›** ou deslize.

### Relógio e refresh

- O relógio é atualizado na virada do minuto, com refresh "ui" (sem piscar). Em **Ajustes** da aba Hoje, **Relógio do painel** troca entre 1, 5 e 15 minutos (com a economia de bateria, no mínimo 5).
- **Atualizar só o relógio a cada minuto** (**Tela e aparência › Painel**, ligado): quando só os números mudam, o e-ink atualiza apenas a faixa do relógio.
- **Refresh completo** a cada 15 min (configurável no mesmo submenu) limpa os fantasmas do e-ink.
- **Painel aberto** (no topo do menu): **Bloquear como o KOReader**, **Não bloquear na tomada** (padrão) ou **Nunca bloquear**. Só vale com o painel na frente. **Nunca bloquear** gasta bateria; com a economia de bateria ligada, só vale na tomada.
- **Tempo do bloqueio no canto** (**Tela e aparência › Painel**): quanto a última tela de bloqueio levou para aparecer. Acima de 2 segundos, "bloqueio lento" aparece mesmo desligado; toque para ver o diagnóstico.

### Ajustes de cada aba

A aba **Ajustes** abre os ajustes da aba que está na tela. Um toque troca na hora e o painel é redesenhado; os itens com › abrem uma janela ou fazem a ação. **Mais ajustes…** abre o menu completo.

![Ajustes do painel](popup-ajustes.png)

- **Hoje**: o modo do painel e o da tela de descanso, o modo de cada horário (em Muda com a hora), os grupos de tarefas, **Almanaque** (Sol, Lua, Estação do ano, Próximo feriado, Manchetes das notícias), **Fechar com um toque fora das áreas**, **Resumo da manhã** e **Relógio do painel**.
- **Semana**: faixa da semana no alto, feriados nacionais, calendário de cada evento, convites recusados, tarefas com prazo na agenda e **Atualizar os calendários agora**.
- **Tarefas**: a fonte (Mindwtr ou TaskNotes), **Nova tarefa**, **Projetos**, **Projetos nesta página**, tarefas com prazo na agenda e atualizar.
- **Notas**: **Pasta no Kindle**, **Servidor WebDAV**, **Navegar no cofre**, **Buscar no cofre**, **Nota do dia**, **Sincronizar agora** e **Navegar no servidor**.
- **Notícias**: os grupos de feeds, **Manchetes no Almanaque**, **Limpeza automática** e **Atualizar as notícias agora**.

### Aba Hoje

Mostra o dia num relance: relógio e data, clima, a linha de hoje ("3 eventos hoje · próximo 14:00 Reunião"), tarefas, agenda, livros, sua leitura e o grifo, conforme o **Modelo do painel**.

- **Resumo da manhã** (**Tela e aparência › Painel**): a primeira vez que o painel abre no dia, entre 5 h e 11 h, mostra por cima os eventos, as tarefas e o tempo de hoje em letras grandes.
- **Lembrete**: uma faixa no topo avisa "Em 10 min · Reunião · Sala 2"; toque para abrir a agenda (veja [Agenda](#lembretes)).
- **"atualizado 21:10"** no canto de cima diz quando chegaram os dados; o toque atualiza tudo. Se calendários, clima ou tarefas ficarem sem atualizar por mais que o dobro do intervalo automático (no mínimo 6 h), o canto mostra **"atualizado há 7 h"**: é o sinal de que falta Wi-Fi.
- **A linha "Dos seus plugins"**: embaixo da data, só quando há algo: grifos para revisar (Page Scrubber), tarefas abertas da nota do dia (Obsidian), TaskNotes para hoje e notícias salvas. O toque abre a janela **Dos seus plugins** (também em **Ver agora**), com os personagens do capítulo (X-Ray original ou offline) e os botões **X-Ray** e **Estudar** (Page Scrubber).

#### Clima

1. **Repouso › Avançado › Clima › Cidade** → digite o nome (ex.: "São Paulo") → escolha na lista. Ou use **Coordenadas manuais…** (ex.: `-23.5505, -46.6333`).
2. O plugin baixa a previsão na hora. Depois, a cada 2 h (configurável), ao acordar o aparelho ou conectar o Wi-Fi, desde que o Wi-Fi já esteja ligado.
3. A previsão fica em `koreader/repouso/.cache/weather.json`, então a tela de descanso mostra o último dado mesmo offline.

No painel: ícone e temperatura atual com a **máxima** e a **mínima** de hoje; a condição, a chuva (**"chuva às 15h (70%)"** quando há chuva provável nas próximas 12 h), umidade e sensação térmica; e, embaixo, o **gráfico das próximas 12 horas** (um ponto por hora, barras da chance de chuva) ou as colunas dos próximos dias, conforme o modo.

**Previsão completa**: toque no clima ou use **Repouso › Ver agora › Ver previsão do tempo**. A janela mostra o tempo agora (temperatura, condição, mínima, máxima, chuva, sensação, umidade, vento), os próximos 7 dias, as próximas horas de 2 em 2, o **gráfico das próximas 24 horas**, o nascer e o pôr do sol e o índice UV. **Atualizar** baixa de novo (com Wi-Fi).

- **Aviso de calor e frio** (**Clima › Aviso de calor e frio**): quando a máxima de hoje chega ao limite de calor (padrão 35°) ou a mínima ao de frio (padrão 8°), a linha "sensação · umidade" vira um aviso em negrito ("Calor forte hoje: até 36°", "Frio amanhã cedo: 6°"). Sem aviso de temperatura, aparece "UV muito alto hoje (9)" quando o índice é 8 ou mais.
- **Ícones do clima** (**Clima**) podem ser desligados. Depois do pôr do sol, céu limpo e parcialmente nublado aparecem com a lua.
- **Pirate Weather (opcional)**: em **Clima › Fonte** escolha **Automática** (Pirate Weather se houver chave, senão Open-Meteo), **Open-Meteo** ou **Pirate Weather**. A chave gratuita de [pirateweather.net](https://pirateweather.net) vai em **Clima › Fonte › Chave do Pirate Weather…** (o campo esconde o texto) ou na primeira linha de `koreader/repouso/pirateweather.txt`. Se o Pirate Weather falhar, o clima vem do Open-Meteo na hora, com aviso. A chave não entra no registro, nos avisos nem no relatório.
- Dados de [Open-Meteo](https://open-meteo.com) (CC BY 4.0), sem chave. Sem cidade definida, o clima não aparece e o relógio fica centralizado.

#### Lendo agora e próximas leituras

- **Lendo agora**: capa, título, autor e porcentagem lida com barra de progresso. Com um livro aberto, mostra esse livro e a página atual (com **páginas de referência** ligadas no livro, "p. 153 de 320" usa o número do livro impresso). Na biblioteca, o livro mais recente do histórico ainda em leitura. **CONTINUAR ›** abre o último livro.
- **Tempo para terminar** (com o plugin Estatísticas): "faltam ~2 h 10", pela sua média por página nesse livro (a mesma conta do SimpleUI). Com **Tela e aparência › Metas de leitura › Previsão de término do livro**, também em quantos dias, pela sua média diária das últimas 2 semanas ("~12 h · ~64 dias"; só com 5 min ou mais por dia). O toque longo no livro mostra a conta por extenso, em **Para terminar**.
- **Toque longo num livro** (no painel): detalhes com título, autor, porcentagem, situação, último grifo e os personagens do capítulo, com **Abrir**, **Hoje não** (some das sugestões até amanhã), **Nunca** (não sugere mais), **Nota** (nota do Tomedown) e, com o AI Assistant e o livro aberto, **Resumo (IA)**. Para desfazer o "Nunca": **Livros e leitura › Próximas leituras › Voltar a sugerir os livros marcados "Nunca"**. Para esconder o livro atual: **Livros e leitura › Próximas leituras › Mostrar livro atual**.
- **Nota do livro** (com o plugin **Tomedown**): o Repouso lê, sem alterar nada e sem internet, a nota em Markdown que o Tomedown grava (`Autor - Título.md`) e mostra a situação, o texto de **Minhas notas** e os grifos por capítulo. Abre pelo botão **Nota** ou por **Ver agora › Nota do livro atual**.

**Próximas leituras.** A primeira fonte é a sua lista **"Quero ler" / To Be Read**, na ordem da lista. O plugin procura: (1) a coleção escolhida em **Livros e leitura › Próximas leituras › Fonte das próximas leituras › Escolher coleção…**; (2) a lista guardada nas configurações do SimpleUI; (3) uma coleção do KOReader chamada "Quero ler", "To Be Read", "TBR", "Para ler", "A ler" ou "Want to read". Livros terminados ou abandonados saem da lista. Em **Fonte das próximas leituras**: **Lista "Quero ler" + sugestões** (padrão), **Só a lista "Quero ler"** ou **Só sugestões automáticas**. O item **Lista: …** mostra qual lista foi encontrada.

**Sugestões automáticas**: livros **nunca abertos** da pasta de livros (por padrão, a pasta inicial do KOReader), nesta ordem: (1) **próximo volume de uma série** que você leu ("Próximo da série: 3 de 5 · Saga") e o que **chegou do Calibre** sem fio nos últimos 7 dias; (2) **mesmo autor** de um livro lido recentemente; (3) **da sua coleção**; (4) **novo na biblioteca**; (5) **escolha do dia**. Título, autor, série e capa vêm do cache do **Navegador de capas** (o mesmo do SimpleUI): abra a pasta uma vez no modo mosaico para indexar. As sugestões são recalculadas ao fechar ou terminar um livro, ou a cada 6 h (**Livros e leitura › Próximas leituras › Recalcular sugestões** faz na hora).

#### Sua leitura e metas

- **Sua leitura no painel**: as barras da semana (de início) ou três **cartões**: **Hoje** (tempo e páginas lidas), **Média diária** (últimos 7 dias) e **Sequência** (dias seguidos). Troque em **Ajustes**. Cada cartão abre a sua janela (*Leitura de hoje*, *Leitura da semana*, *Sequência*). A contagem é igual à do SimpleUI, inclusive os **dias congelados** dele (só lidos, nunca alterados).
- **Metas** (**Tela e aparência › Metas de leitura**): **Meta diária** (15, 30, 45 ou 60 min; "faltam 12 min para a meta") e **Meta do ano** em livros ("2026: 17 de 24 livros"). **Usar o Reading Insights** (ligado): com esse plugin instalado, os cartões abrem a janela dele, a meta do ano vem dele quando a do Repouso está em 0 e a contagem de livros terminados é a mesma (só leitura).
- **Leitura da semana**: toque nas estatísticas ou use **Ver agora › Leitura da semana**. Total da semana, média por dia, dias com meta cumprida, os últimos 7 dias em barras e os livros terminados no mês.
- Os dados vêm do banco do plugin Estatísticas do KOReader (`settings/statistics.sqlite3`), lidos com o aparelho acordado; sem o plugin, nada aparece. Na tela de descanso, os números de leitura só aparecem nos modos Completo e Leitura.

### Aba Semana

Os próximos 7 dias, um bloco por dia, com os dias livres numa linha discreta; sobrando espaço, a semana seguinte. Toque num evento para ver os detalhes. **7.4**: na faixa dos dias no alto, toque num dia para ver numa janela os eventos dele e as tarefas com prazo nesse dia (Mindwtr). Veja [Agenda](#4-agenda).

### Aba Tarefas

Foco, para hoje, próximas ações, próximos prazos, aguardando e os projetos com "7 de 9" e barra de progresso (Mindwtr), ou para hoje, próximas datas e sem data (TaskNotes). **+ Nova tarefa** no alto abre o teclado. Veja [Tarefas](#5-tarefas-mindwtr-e-tasknotes).

### Aba Notas

Uma nota ou uma pasta do cofre do Obsidian, numa área de leitura com páginas. Veja [Notas e cofre do Obsidian](#6-notas-e-cofre-do-obsidian).

### Aba Notícias

No alto, dois botões grandes: **Jornal do dia** e **Atualizar** (7.5.1). Embaixo, quantas notícias são novas e a hora da última atualização; a primeira não lida em destaque; as outras por dia, com ✓ nas lidas. **Todas as notícias ›** abre a janela. Veja [Notícias](#7-notícias).

### Atalhos e gestos

- **Ações rápidas do SimpleUI** (pela API pública dele): **Repouso** (abre o painel), **Agenda**, **Clima**, **Notícias**, **Tarefas**, **Nova tarefa** (abre direto o teclado), **Leitura** (a leitura da semana) e **Livro atual** (os detalhes do livro em leitura). Para usar: SimpleUI › Ações rápidas › adicionar → "Repouso". No SimpleUI 3.x, elas usam os símbolos da fonte de ícones dele.
- **Ações do KOReader** (**Configurações › Gestos** e qualquer atalho que aceite ações do sistema): `Repouso: painel`, `Repouso: atualizar calendários e clima`, `Repouso: agenda (14 dias)`, `Repouso: previsão do tempo`, `Repouso: notícias (RSS)`, `Repouso: tarefas do Mindwtr`, `Repouso: nova tarefa no Mindwtr`, `Repouso: leitura da semana` e `Repouso: livro em leitura`.
- O Repouso **convive** com o SimpleUI: não altera o FileManager, a home nem as barras dele; a tela de descanso é uma tela cheia própria, e ao fechar o SimpleUI volta como estava. As capas vêm do mesmo cache, sem indexar em dobro. Ao abrir um livro pelo painel, o painel sai com a marca de "fechamento de propósito" do SimpleUI.

---

## 4. Agenda

### Adicionar calendários

| Fonte | Como |
|---|---|
| Arquivos locais | Copie `*.ics` para `koreader/repouso/` |
| URLs | **Repouso › Avançado › Agenda e tarefas › Calendário › Adicionar URL…** (`https://`, `http://` ou `webcal://`) |
| Arquivo `calendarios.txt` | `koreader/repouso/calendarios.txt`, uma URL por linha: o jeito mais fácil de colocar URLs longas sem digitar no Kindle. Veja `exemplo/calendarios.txt` |
| CalDAV com senha | A mesma janela ou o `calendarios.txt`, com `caldav ` antes do endereço (abaixo) |

**Google Agenda (sem chave de API).** O Google fornece uma **URL secreta**, que já contém o acesso:

1. No computador, abra calendar.google.com › ⚙ **Configurações**.
2. Em *Configurações das minhas agendas*, clique na agenda › **Integrar agenda**.
3. Copie o **Endereço secreto no formato iCal** (termina em `/basic.ics`).
4. Pelo cabo USB, ponha essa URL numa linha de `koreader/repouso/calendarios.txt`.
5. No Kindle: **Repouso › Avançado › Agenda e tarefas › Calendário › Atualizar agora**.

**Trate essa URL como uma senha**: quem tiver a URL vê sua agenda. Não a coloque em repositórios. Se ela vazar, use **Redefinir** na mesma tela do Google.

**CalDAV com usuário e senha (Nextcloud, Fastmail, iCloud…).**

1. Cadastre o servidor em **Ferramentas › Armazenamento em nuvem** do KOReader como WebDAV, com endereço, usuário e senha (de preferência uma senha de aplicativo).
2. Adicione o calendário com `caldav ` antes do endereço da coleção: `caldav https://nuvem.exemplo.com/remote.php/dav/calendars/ana/pessoal/` (com etiqueta: `Pessoal | caldav https://…`).

O plugin acha o servidor pelo endereço e lê usuário e senha de lá na hora, sem guardar cópia. Pede só os eventos das últimas 2 semanas ao próximo ano (`REPORT`); se o servidor não aceitar, baixa o calendário inteiro. Foi testado com respostas simuladas, não com cada serviço: se o seu não funcionar, mande o relatório (veja [Problemas](#9-problemas-e-diagnóstico)).

**Etiquetas.** Com mais de um calendário, cada evento mostra de qual veio. O nome vem de um comentário logo acima da URL (`# Trabalho`) ou da forma `Trabalho | https://…`; senão do nome do calendário (`X-WR-CALNAME`); senão do nome do arquivo. **Calendário de cada evento: nome ou símbolo** (**Agenda e tarefas**) troca o nome por ● ◆ ▲, com a legenda ao lado de AGENDA. A URL nunca aparece na tela nem nas mensagens de erro.

**Quando atualiza.** As URLs são baixadas para `koreader/repouso/.cache/` (a agenda continua offline). **Atualização automática** (**Calendário**, padrão a cada 6 h) só com o Wi-Fi **já** conectado, ao acordar ou ao conectar. **Atualizar agora** (ou toque longo no painel) liga o Wi-Fi se for preciso. O Repouso só baixa o que mudou (ETag e Last-Modified).

### Ver a agenda

- **Janela da agenda**: toque na agenda do painel, **Ver agora › Ver agenda (14 dias)** ou o gesto. Os próximos 14 dias, agrupados por dia, com horário, local e calendário; os dias sem nada aparecem discretos ("sem eventos"). Toque num evento para ver título completo, horário, local, calendário e descrição (sem HTML, sem links e sem o bloco de convite de videochamada). **‹ Agenda** volta para a mesma página.
- **Mês inteiro**: toque no relógio, na data ou na faixa da semana; toque num dia marcado para ver os eventos (‹ Anterior / Próximo › até 12 meses). **Semana** mostra os próximos 7 dias em lista; **‹ Mês** volta.
- **Linha de hoje** sob a data: "3 eventos hoje · próximo 14:00 Reunião", "agora: Aula (termina em 20 min)" ou "1 evento hoje (dia todo)". Some quando não há nada.
- No **Calendário**: **Dias à frente**, **Máximo de eventos** e **Mostrar local do evento** (um endereço que não cabe perde as últimas partes, em vez de ser cortado no meio).

### Escolher o que aparece

- **Calendários na tela** (**Agenda e tarefas**): para cada calendário, **Sempre mostrar**, **Esconder no fim de semana** ou **Nunca mostrar na tela**. Vale só para o painel e a tela de descanso; a janela da agenda mostra tudo.
- **Esconder eventos por palavra** (**Agenda e tarefas**): uma palavra por linha; eventos com ela no título somem da tela (maiúsculas e acentos não importam).
- **Esconder convites recusados** (**Agenda e tarefas**, ligado): no Google Agenda, o endereço iCal traz também os convites que você recusou; o plugin reconhece a sua resposta pelo nome do calendário principal e esconde esses eventos. Nada é enviado.
- **Feriados** (**Agenda e tarefas › Feriados**, ligado): os feriados nacionais do Brasil, calculados no Kindle, sem rede, com a etiqueta **Feriado** (não contam no "N eventos hoje" e não se repetem se um calendário já os traz). Escolha o **estado** para somar os estaduais de data fixa (lista de melhor esforço: confira com o calendário oficial). Para os seus, crie `koreader/repouso/feriados.txt`: `23/03 Aniversário da cidade` (todo ano) ou `15/08/2027 Ponte` (só naquele ano). Veja `exemplo/feriados.txt`.

### Lembretes

- **Lembrete antes do evento** (**Calendário**; desligado, 5, 15, 30 ou 60 min; padrão 15): no painel, uma faixa no topo avisa "Em 10 min · Reunião · Sala 2". Toque para abrir a agenda.
- **Lembrete também para tarefas com hora**: tarefas do Mindwtr com prazo e horário ganham "Em 10 min · Tarefa: …". Eventos têm preferência.
- **Guarda-chuva no lembrete** (**Agenda e tarefas**): se o evento tem local e a previsão indica chuva (50% ou mais) até o fim dele, o lembrete termina com "· leve guarda-chuva".

### O que o leitor de `.ics` entende

- eventos de dia inteiro e com horário, `DURATION`, eventos cancelados;
- **fusos horários**: UTC, `TZID` com as definições `VTIMEZONE` do próprio arquivo (inclusive horário de verão), e uma tabela embutida para quando o arquivo não traz a definição (fusos do Brasil, UTC, principais da Europa e dos EUA);
- **repetições** (`RRULE`): diária, semanal, mensal e anual, com `INTERVAL`, `COUNT`, `UNTIL`, `WKST`, `BYDAY` com ordinal ("2ª terça", "última sexta"), `BYMONTHDAY` (inclusive "último dia do mês"), `BYMONTH`, `BYYEARDAY` e `BYSETPOS` ("último dia útil");
- `RDATE`, `EXDATE` e ocorrências alteradas (`RECURRENCE-ID`).

As repetições são expandidas uma vez por dia (ou quando um arquivo muda), com o aparelho acordado.

---

## 5. Tarefas (Mindwtr e TaskNotes)

A aba Tarefas usa o **Mindwtr** ou o **TaskNotes**. Sem escolha nos **Ajustes** da aba, o TaskNotes encontrado no cofre vem antes do Mindwtr.

![Janela de tarefas](popup-tarefas.png) ![Detalhes de uma tarefa](popup-tarefa-detalhes.png) ![Projetos do Mindwtr](popup-projetos.png)

### Mindwtr (WebDAV)

O [Mindwtr](https://github.com/dongdongbh/Mindwtr) é um app de tarefas no estilo GTD. Se você sincroniza o Mindwtr por **WebDAV**, o Repouso lê e grava as mesmas tarefas.

**Configurar com o servidor do KOReader (recomendado).** Se o mesmo WebDAV já está em **Ferramentas › Armazenamento em nuvem**:

1. **Repouso › Avançado › Agenda e tarefas › Tarefas (Mindwtr) › Servidor do KOReader…** e escolha o servidor (ou use o passo 3 da Configuração guiada).
2. Navegue até a pasta do Mindwtr. A pasta certa mostra "data.json do Mindwtr encontrado aqui" e **✓ Usar esta pasta**. Se a listagem não funcionar, use **Digitar caminho…**.
3. **Atualizar tarefas agora** (ou toque longo no painel). Depois, as tarefas são atualizadas junto com os calendários.

O Repouso guarda só o nome e o endereço do servidor e a pasta; usuário e senha continuam no Armazenamento em nuvem. **À mão** (**Configurar à mão**): **Pasta WebDAV…**, **Usuário…** e **Senha…** (use uma senha de aplicativo; ela fica gravada em `koreader/settings/repouso.lua`). Só vale quando nenhum servidor do KOReader está escolhido.

**Ver as tarefas**: aba **Tarefas**, **Repouso › Ver agora › Ver tarefas**, o botão **Tarefas** na janela da agenda, a ação rápida **Tarefas** ou um gesto. As listas:

- **Foco**: as tarefas com estrela;
- **Para hoje**: as que vencem hoje e as **atrasadas**, em negrito;
- **Caixa de entrada**: as que acabaram de chegar, inclusive as criadas no Kindle;
- **Próximas ações**, **Próximos prazos**, **Aguardando** e **Algum dia**. Uma tarefa nunca aparece em duas listas; tarefas com início no futuro só aparecem quando a data chega.

**Grupos na aba Hoje** (**Ajustes** da aba Hoje, só com o Mindwtr): escolha quais grupos aparecem no painel (Foco, Para hoje, Caixa de entrada, Próximas ações, Próximos prazos). A aba Tarefas e a tela de descanso mostram todos.

**Marcar, adiar e criar.** O Kindle muda só quatro coisas no Mindwtr: **Feita ✓** e **Amanhã** nos detalhes de uma tarefa (com confirmação), os itens da lista de uma tarefa (7.5.3) e **+ Nota** (a tarefa vai para a Caixa de entrada). A ação rápida **Nova tarefa**, o gesto `Repouso: nova tarefa no Mindwtr` e **+ Nova tarefa** no alto da aba Tarefas abrem direto o teclado. A gravação troca só a tarefa certa; se o Mindwtr gravou no meio do caminho, o Repouso relê e tenta de novo uma vez.

**Sem Wi-Fi.** Uma tarefa nova vai direto para a fila e já aparece na Caixa de entrada com "esperando o Wi-Fi". **Feita ✓** e **Amanhã** perguntam: **Enviar depois** põe a mudança na fila, que vai sozinha quando o Wi-Fi conectar, na ordem dos toques; **Ligar Wi-Fi** grava na hora. A janela Tarefas mostra quantas mudanças esperam e, se o envio falhar, "N não enviada(s)" com o erro.

**Por vir · próximos 7 dias** (7.5.5): na janela Tarefas, depois das próximas ações, e na página Tarefas do painel. Segue a regra da tela Foco do Mindwtr: próximas ações com início depois de hoje e até o 7º dia seguinte, em ordem de início. Cada tarefa mostra projeto, contextos, prazo e lista (por exemplo, "lista 0/6"), e abaixo **→ Início: Amanhã · 14:00**. O número entre parênteses é o total.

**Detalhes**: toque numa tarefa para ver descrição (com Markdown), lista de itens (7.5.3: um toque num item marca ✓ ou desmarca ○; os itens mudados vão para o Mindwtr numa gravação só, alguns segundos depois do último toque, ou esperam o Wi-Fi na fila), prazo, início, projeto, contextos, etiquetas, local, prioridade, energia, tempo estimado, responsável e repetição. **‹ Tarefas** volta.

**Projetos**: **Projetos** na janela de tarefas ou **Tarefas (Mindwtr) › Ver projetos**. Cada projeto ativo com "4 de 9 feitas", barra de progresso, os contextos das tarefas abertas e o prazo ("Prazo 20/12 · faltam 8 dias", em negrito quando vence hoje ou está atrasado).

**Na tela.**

- Sob a data, **"2 tarefas para hoje ›"** (com "· 1 atrasada" quando há atrasadas): o toque abre a janela de tarefas. Aparece nos modos que mostram o resumo de hoje.
- **Lista da tarefa em foco na tela** (**Tarefas (Mindwtr)**): uma linha com os itens que faltam da lista da tarefa em foco: "Lista 2 de 5: Leite · Pão · Café".
- **Tarefas com prazo na agenda** (**Tarefas (Mindwtr)** ou **Ajustes** das abas Semana e Tarefas): as tarefas com prazo hoje ou nos próximos dias entram na agenda com a etiqueta **Tarefa**. Se o Mindwtr também sincroniza as tarefas com o Google Agenda, a cópia que chega pelo calendário sai da agenda e fica só a tarefa.

**Limites.** Com a criptografia da sincronização ligada no Mindwtr (`data.enc.json`), o Kindle não consegue ler: o plugin avisa. O download reduz o arquivo a uma lista pequena (`.cache/mindwtr.txt`); a tela de descanso só lê essa lista.

### TaskNotes (Obsidian)

Se você usa o plugin TaskNotes no Obsidian (uma nota por tarefa), o Repouso lê as tarefas na **cópia do cofre no Kindle** (veja a seção 6). Ele segue a configuração do TaskNotes (`.obsidian/plugins/tasknotes/data.json`, que a sincronização também traz): a pasta das tarefas, se uma nota vira tarefa pela etiqueta ou por uma propriedade, os nomes dos campos e quais status contam como feitos. Sem essa configuração, usa os padrões: pasta `TaskNotes/Tasks`, etiqueta `task`, status `done` = feita.

- Na aba **Tarefas** (escolha **TaskNotes** nos **Ajustes** da aba, ou deixe sem escolha): **Para hoje** (prazo ou data marcada até hoje; atrasadas primeiro, depois a prioridade), **Próximas datas** e **Sem data**.
- **+ Nova tarefa** cria a nota da tarefa na pasta do TaskNotes (título no nome do arquivo, status e prioridade padrão, a etiqueta).
- Um toque numa tarefa mostra os detalhes e o texto da nota (com Markdown), com **Feita** (grava o status de feita e a data de conclusão) e **Ver a nota**.
- Na linha **Dos seus plugins**: "TaskNotes: 3 para hoje (1 atrasada)".
- As tarefas recorrentes aparecem no dia, mas são marcadas no Obsidian (o TaskNotes calcula a próxima vez). Arquivadas e feitas ficam de fora.
- Com **uma nota só** sincronizada (seção 6), a sincronização traz também a pasta das tarefas e a configuração do TaskNotes. Se a pasta das tarefas ainda não chegou, a aba mostra **+ Nova tarefa** e um aviso para sincronizar.
- A aba Notas não lista as notas da pasta das tarefas (elas ficam na aba Tarefas).

---

## 6. Notas e cofre do Obsidian

O Repouso guarda uma **cópia do cofre do Obsidian no Kindle**, que você lê, navega e anota sem Wi-Fi. Com um servidor WebDAV (Koofr, Nextcloud…), a cópia fica igual à do servidor nos dois sentidos.

![Página Notas](painel-notas.png) ![Anotar em tela cheia](anotar.png) ![Cofre no Kindle](cofre.png) ![Nota com títulos e ligações](cofre-nota.png)

### Configurar o cofre

Em **Repouso › Avançado › Cofre do Obsidian**:

- **Pasta no Kindle**: onde fica a cópia. Sem servidor, ela pode vir por outro caminho (Syncthing, cabo USB). Sem escolha, a sincronização sugere `Obsidian` na pasta inicial do KOReader. Toque longo: nenhuma pasta.
- **Sincronizar com WebDAV**: escolha um servidor do **Armazenamento em nuvem** do KOReader e navegue até o cofre. Na lista: **Usar a pasta inteira** (a pasta e as subpastas) ou **Só a nota: Kindle.md** (só aquela nota). Em **Digitar caminho…**, um caminho terminado em `.md` escolhe uma nota. Toque longo: parar de sincronizar (a cópia fica no Kindle).
- **Sincronizar agora**: liga o Wi-Fi e sincroniza; entre parênteses, a última vez e o resultado ("hoje 10:32 · 2 notas baixadas").
- **Cofre no servidor (Wi-Fi)**: o navegador do cofre no servidor (abaixo).

**Exemplo com o Koofr.** No KOReader, **Ferramentas › Armazenamento em nuvem › + › WebDAV**: endereço `https://app.koofr.net/dav/Koofr`, o e-mail da conta e uma **senha de app** (no Koofr: Preferências › Senhas › Gerar senha). Depois, **Repouso › Avançado › Cofre do Obsidian › Sincronizar com WebDAV** e escolha a pasta do cofre (ex.: `/Obsidian`).

**A raiz do cofre.** Se a nota escolhida fica numa subpasta, na primeira sincronização o Repouso procura a pasta de cima que tem `.obsidian` e passa a sincronizar a partir dela (a cópia muda de lugar junto, sem perder anotações). Assim chegam a pasta do TaskNotes e a configuração das notas diárias. Com a pasta inteira, a pasta escolhida continua sendo a sincronizada: para as tarefas, escolha a raiz do cofre.

### Como sincroniza

- O servidor é listado pasta por pasta (PROPFIND). O que mudou lá (pela ETag) desce; o que mudou no Kindle (pela data e pelo tamanho) sobe.
- **Mudou dos dois lados**: a versão do servidor fica no lugar e a do Kindle fica ao lado, como `nota (Kindle).md`, nos dois lados. Nada se perde.
- Apagada no servidor e intocada no Kindle, a nota sai do Kindle. Uma exclusão feita no Kindle (veja abaixo) sobe na próxima sincronização; se a nota mudou no Obsidian nesse meio-tempo, a versão de lá volta.
- Entram só as notas `.md` (até 2 MB), `.obsidian/daily-notes.json` e a configuração do TaskNotes. Ficam de fora as pastas ocultas (`.trash`, `.git`), as imagens e os nomes com `: ? * " < > |`, que o cartão do Kindle não aceita.
- Limites: 3.000 arquivos e 400 pastas. Uma primeira cópia grande para em 4 minutos e continua na próxima.
- **Quando roda**: com o **Atualizar** do painel, com a atualização automática (no máximo uma vez por hora) e logo depois de cada anotação, com o Wi-Fi ligado; sempre em segundo plano, uma de cada vez, nunca no bloqueio. Usuário e senha são lidos do Armazenamento em nuvem na hora e não vão para o arquivo exportado.
- Servidores como o Koofr marcam as pastas de um jeito próprio; o Repouso reconhece todas as formas comuns.

### Aba Notas

- **Em cima**: **+ Nota**, **Hoje** (a nota do dia), **Cofre ›** e, com servidor, **Sincronizar**. Com uma nota só: **+ Anotar**, **Cofre ›** e **Sincronizar**.
- **Área de leitura**: a nota aparece numa caixa, uma página por vez, sem abrir. Embaixo, **▲**, a página ("2 / 5"), **▼** e **Abrir ›**. Tocar no texto vira a página (metade direita avança, esquerda volta); o toque longo abre a nota no teclado para editar. Com uma nota só, a área começa no fim (as anotações mais recentes). Notas muito longas mostram na área os últimos (ou primeiros) 150 parágrafos.
- **Lista** (com uma pasta): primeiro as fixadas (★), depois as mais recentes; a escolhida tem ▸. Tocar num título mostra o texto na área; tocar de novo abre.
- **Caixas de tarefa**: um toque numa caixa "○" marca a tarefa e grava na nota ("- [ ]" vira "- [x]"); outro toque desmarca. Com servidor, a sincronização roda em seguida.
- **Sem servidor**: com só a **Pasta no Kindle** escolhida, a aba funciona igual, só no Kindle.

### Anotar, editar, criar e excluir

- **Anotar** (**+ Anotar** ou na janela da nota): teclado em tela cheia, com as últimas 5 linhas da nota em cima. **Salvar** acrescenta `- 18:40 · texto` no fim, embaixo do título do dia `## 14/12/2026 · segunda` (o título entra quando o último `##` da nota não é o de hoje). **Salvar e nova** grava e abre outra anotação em branco.
- **Editar**: o texto inteiro no teclado (notas de até 48 KB).
- **Barra de Markdown** nos dois editores: negrito, itálico, título (`## `), lista (`- `), caixa de tarefa (`- [ ] `) e ligação (`[[]]`).
- **Rascunho automático**: o texto vai para um rascunho local 3 segundos depois de você parar de digitar (fora do cofre, sem sincronizar). Ao abrir a mesma nota, ele volta com o aviso "Rascunho recuperado". **Salvar** grava e apaga o rascunho; **Fechar** guarda o rascunho; **Descartar** volta ao texto salvo. Rascunhos com mais de 30 dias somem.
- **Nota nova** (**+ Nota**, ou **+ Nova aqui** no navegador do cofre): pede o título e cria `Título.md` (sem apagar uma que já existe: `Título 2.md`), com as propriedades `criada`, `origem: Kindle` e `tags: [kindle]`.
- **Excluir** (na janela da nota ou no editor; com confirmação): a nota sai do Kindle na hora e, com servidor, do servidor na próxima sincronização.
- Cada gravação no Kindle é inteira ou nada (arquivo ao lado e troca de nome). No bloqueio, nada é gravado.

### Cofre no Kindle (sem Wi-Fi)

**Cofre ›** na aba Notas (ou **Navegar no cofre** nos Ajustes da aba Notas) abre a cópia do cofre no Kindle, na hora e sem rede.

- O subtítulo mostra o caminho ("Cofre › Projetos") e a contagem; cada pasta mostra quantas notas tem (contando as subpastas). Pastas ocultas e configurações não aparecem.
- Na raiz: **Fixadas**, **Abertas há pouco** (as 5 últimas) e **Todas**.
- **‹ Pasta acima** volta à pasta de cima, na página da lista onde você estava. **Ordem** troca entre recentes e nome (fica guardada). **+ Nova aqui** cria a nota na pasta aberta. **No servidor** abre o navegador do servidor (com Wi-Fi).
- **Fixadas e abertas há pouco**: até 12 fixadas (a mais antiga sai) e as 10 últimas abertas.

**Buscar** (botão **Buscar** no cofre, ou **Buscar no cofre** nos Ajustes da aba Notas):

- **Nome**: procura no nome e no caminho, sem diferença de acentos nem maiúsculas (os que começam com o texto vêm antes).
- **Nome e texto**: também lê as notas (até 600 notas, 256 KB de cada e 8 segundos; até 40 resultados) e mostra o trecho. A nota aberta pela busca tem **‹ Voltar** para os resultados.

**Janela da nota.** Na primeira linha, **Títulos**, **Ligações**, **☆ Fixar** e **Na página** (mostra a nota na área de leitura da aba Notas); na segunda, **Anotar**, **Editar**, **Excluir** e **Fechar** (ou **‹ Voltar**, quando veio do cofre, da busca ou das ligações). O subtítulo mostra a pasta. Excluir uma nota aberta pelo cofre volta ao cofre.

- **Títulos**: a lista dos títulos (#) da nota, com o recuo do nível e a página; o toque abre a nota nessa página.
- **Ligações**: as [[ligações]] da nota, com o apelido quando há ([[Nota|apelido]]); o toque abre a nota ligada. A ligação é resolvida pelo caminho exato a partir da raiz do cofre, depois a mesma pasta da nota, depois o caminho mais curto (maiúsculas não contam). Ligações para notas que não estão no Kindle aparecem apagadas; anexos e imagens (![[ ]]) ficam de fora. **Procurar as notas que apontam para esta** lê o cofre só quando você pede (mesmos limites da busca).
- **Markdown** nas janelas: títulos, listas com recuo, caixas (○ e ✓), citações e avisos do Obsidian, blocos de código, linhas e tabelas simples. Links, negrito, itálico, realces, comentários (%%…%%) e ids de bloco viram texto limpo. Imagens não são mostradas.

### Nota do dia

**Hoje** (na aba Notas, no cofre ou **Nota do dia** nos Ajustes da aba Notas) segue o plugin **Notas diárias** do Obsidian (`.obsidian/daily-notes.json`, trazido pela sincronização): a pasta, o formato do nome e o modelo. Sem essa configuração, `AAAA-MM-DD.md` na raiz. Se a nota não existe, é criada com o modelo (se ele estiver no Kindle), trocando {{title}}, {{date}}, {{time}} e {{date:FORMATO}}; sem modelo, com o começo de nota do Repouso.

As tarefas `- [ ]` e `- [/]` ainda abertas da nota do dia (até 12) aparecem na linha e na janela **Dos seus plugins**, lidas no painel no máximo a cada 5 minutos (nunca no bloqueio).

### Cofre no servidor (Wi-Fi)

**Repouso › Avançado › Cofre do Obsidian › Cofre no servidor (Wi-Fi)**, **Navegar no servidor** nos Ajustes da aba Notas ou **No servidor** no cofre do Kindle: o cofre inteiro no servidor, pasta por pasta, como o navegador do Armazenamento em nuvem do KOReader. As pastas primeiro, depois as notas (com o tamanho); pastas ocultas e arquivos que não são notas ficam de fora (só contados). Toque numa pasta para entrar, em **‹ Pasta acima** para voltar (à página onde você estava) e numa nota para ler o texto do servidor. **No Kindle** abre a cópia, quando existe (com anotar, títulos e ligações). **Excluir** (com confirmação) apaga a nota no servidor na hora e, se há cópia no Kindle, a cópia também; se o servidor recusar, nada muda no Kindle. Pastas não são excluídas por aqui. Precisa do Wi-Fi.

### Memória e bateria

O índice do cofre (só nomes, horas e tamanhos) fica na memória por 2 minutos e é esquecido a cada gravação ou sincronização. Os textos só são lidos na busca no texto e nas ligações de volta, quando você pede. Nada disso roda no bloqueio.

---


### Grafo e etiquetas (7.3)

- **Grafo da nota**: na janela da nota, **Mais… › Grafo** (ou **Ligações › Ver o grafo**) desenha a nota no centro, as que ela cita e as que a citam em volta (**Só as diretas**: as notas ligadas a ela; **Ver 2 passos**: também as ligadas a essas, as ligações das ligações). Bolinha cheia: nota no Kindle; anel: nota que ainda não existe. O primeiro toque destaca e mostra o nome; o segundo (ou **Abrir**) abre. **Lista** mostra o mesmo em texto.
- **Etiquetas**: na raiz do cofre, **Etiquetas** lista as `#etiquetas` (também as das propriedades `tags:`), com as subetiquetas dentro das de cima; toque para ver as notas.
- **Índice das ligações**: guardado em `koreader/repouso/vault-index.lua` e atualizado aos poucos (só o que mudou), com o painel aberto. Para com a tela bloqueada ou com um livro aberto. Enquanto não termina, o grafo avisa "índice incompleto".

### Locais e Obsidian, leitura em tela cheia e grafo (7.4)

- **Duas seções na aba Notas**: no alto, **Locais** e **Obsidian**. As **Locais** ficam só no Kindle (`koreader/repouso/notas`), nunca sincronizam e funcionam sem configurar nada: anotações rápidas, com a mesma área de leitura. **Obsidian** é o cofre: sincroniza, abre o servidor, cria notas que sobem para ele e mostra os grafos. O toque troca de seção na própria página. Sem cofre escolhido, só as Locais (e um atalho para escolher a pasta).
- **Obsidian opcional (7.5.1)**: **Integração com o Obsidian**, nos Ajustes da aba Notas ou em **Avançado › Cofre do Obsidian**, desliga o cofre sem esquecer a pasta e o servidor. Desligada, a aba Notas mostra só as notas locais, ocupando a página toda, e nada sincroniza; as tarefas vêm do Mindwtr, se ele estiver configurado.
- **Notas locais com ligações (7.5.1)**: `[[ligações]]` entre notas locais funcionam como no cofre: toque, **Ligações**, **Grafo** e "N notas apontam para esta". O índice delas fica separado do índice do cofre.
- **Leitura em tela cheia**: as notas (do Kindle e do servidor) abrem como as notícias. Tocar no texto vira a página; o **toque longo seleciona** palavras e mostra **Copiar** e **Anotar trecho em Trechos** (o trecho vai como citação, com a origem, para a nota `Trechos`).
- **Mais…** abre dentro da janela, no lugar do texto, com **‹ Voltar** embaixo.
- **Nota nova num passo só** (7.4.1): depois do título, a nota abre já em edição. A propriedade `criada` vem em dd-mm-aaaa (`criada: 16-12-2026`).
- **Grafo em tela cheia e interativo**: o primeiro toque numa nota mostra o nome; o segundo a põe no meio (anda pelo grafo); **‹ Anterior** volta à de antes; **Abrir** abre a nota marcada. **Global** (ou **Cofre › Grafo**) mostra as notas mais ligadas do cofre e as ligações entre elas: o grafo global inteiro não caberia na tela nem na memória do Kindle.
- **Cofre no servidor**: uma pasta vista há menos de 5 minutos volta sem usar a rede.

### Dataview, Bases e ligações (7.5)

Tudo é calculado só quando você abre a nota, na cópia do cofre no Kindle, sem rede. Num cofre grande, o Repouso lê no máximo 600 notas por consulta e o começo de cada uma, por até 2,5 segundos; quando corta, avisa embaixo do resultado ("parcial").

- **Dataview simples**: um bloco ```` ```dataview ```` vira o resultado.
  - `LIST` ou `TABLE campo, outro AS "Nome"`.
  - `FROM "pasta"` ou `FROM #etiqueta`, com `and`, `or` e `-` para tirar.
  - `WHERE` com `=`, `!=`, `<`, `>`, `<=`, `>=`, `contains(campo, "x")`, `and`, `or` e `!`.
  - `SORT campo DESC` e `LIMIT 10`.
  - Os campos vêm das propriedades, de `campo:: valor` no texto e de `file.name`, `file.folder`, `file.path`, `file.mtime`, `file.ctime`, `file.size` e `file.tags`. Datas em `16-12-2026` ou `2026-12-16` entram na ordem certa.
  - `TASK`, `CALENDAR`, `GROUP BY` e `FLATTEN` mostram um aviso.
  - Blocos `dataviewjs` são JavaScript e não rodam no Kindle: no lugar aparece um aviso. No máximo 5 consultas por nota.
- **Obsidian Bases** (`.base`): os arquivos `.base` sincronizam junto com as notas e abrem em tela cheia.
  - A vista **tabela** mostra uma nota por linha, com as colunas da vista embaixo do nome (`order`, com o `displayName` das propriedades). A vista **cartões** mostra as mesmas linhas em quadros.
  - Valem os filtros do arquivo e os da vista (`and`, `or`, `not`, `file.inFolder("…")`, `file.hasTag("…")`, `file.hasLink("…")` e comparações de propriedades), o `sort`, o `limit` e fórmulas simples (contas, textos, `if`).
  - **Vista…** troca entre as vistas, e o toque numa linha abre a nota.
  - Na nota, `![[Projetos.base]]` mostra a primeira vista, ou a vista do nome em `![[Projetos.base#Ativos]]`.
  - O Repouso só lê o `.base` e nunca grava nele.
- **Ligações com um toque**: na leitura de uma nota, um item de lista, uma linha de tabela ou um parágrafo curto com uma só `[[ligação]]` (também `![[nota]]`) mostra **›**, tem o nome sublinhado (7.5.1) e abre a nota ligada; **‹ Voltar** volta. Só o toque exato abre; tocar ao lado continua virando a página. Com o índice das ligações em dia, o fim da nota mostra **N notas apontam para esta**, que abre a janela **Ligações**.

## 7. Notícias

**Ver agora › Notícias**, a aba Notícias, a ação rápida **Notícias** ou o gesto `Repouso: notícias (RSS)` mostram as manchetes dos grupos de feeds que você escolher, das mais novas para as mais antigas, separadas por dia, com o nome do feed e a hora. O subtítulo conta as novas ("3 novas", "todas lidas"); **Lidas ✓** marca todas.

- **De onde vêm os feeds**: da lista do plugin **RSS Reader** (os feeds locais dele, com os mesmos grupos). Sem o RSS Reader, de `koreader/repouso/feeds.txt` (modelo em `exemplo/feeds.txt`: `# Grupo` e, em cada linha, `Título | URL` ou só a URL).
- **Grupos**: o botão **Grupos** liga e desliga cada grupo (✓). Só os marcados são baixados; sem nenhum marcado, nada é baixado.
- **Quando baixa**: no **Atualizar** da janela (liga o Wi-Fi se preciso) e no toque longo do painel; sozinho, só com o Wi-Fi já ligado e no máximo a cada 3 horas, um feed por vez, esperando você parar de mexer. Cada feed tem até 20 segundos; um feed fora do ar mantém as manchetes da vez anterior. O modo viagem desliga o automático.

### Ler uma notícia

Tocar numa manchete abre a notícia com o texto completo (o do feed, quando já é o texto todo, ou a página da notícia baixada e limpa), numa janela em tela cheia com **A− / A+**, texto justificado (**Avançado › Notícias**) e notícia anterior/próxima. O texto fica guardado para ler sem internet. Sem Wi-Fi ou com a rede fraca, aparece o resumo, com **Texto completo**. Com o Wi-Fi já ligado (e, com a economia de bateria, só na tomada), o Repouso baixa aos poucos o texto completo das mais novas (até 8 por vez). Com o RSS Reader instalado, **Ler artigo** abre a notícia no KOReader pelo próprio RSS Reader.

**Figuras (7.4)**: no texto completo, cada figura aparece como **▣ Figura · toque para ver**, com a legenda. Com o Wi-Fi ligado, o toque baixa só essa imagem para a memória. **Mais… › Ver as figuras** (7.5) abre a **galeria**: uma figura por página, em tela cheia, com a legenda e "Figura 2 de 5". Cada figura só é baixada quando a página dela abre, e a galeria mostra até 12. A figura mantém a proporção original (7.5.1); imagens com mais de 12 megapixels não são abertas. Nada vai para o disco: ao fechar a notícia, as imagens saem da memória. Sem Wi-Fi, fica a legenda. Imagens acima de 1,5 MB não são baixadas.

**Selecionar texto (7.4)**: toque longo numa palavra (ou arraste) para **Copiar** ou **Anotar trecho em Trechos**. Desde a 7.5, como no KOReader, também **Traduzir** e, com um livro ou a biblioteca abertos, **Dicionário**. Com o Page Scrubber ativo, o toque longo continua com ele.

### Jornal do dia

Botão na janela Notícias e, desde a 7.5, também direto na aba Notícias do painel (**Jornal do dia** e **Atualizar** no alto, um toque cada): junta as notícias mostradas (até 40) num arquivo com índice e abre no leitor do KOReader, com páginas, dicionário e o tamanho de letra de sempre (7.5.2: sem o botão Destacar na seleção). Usa o texto completo guardado ou o resumo; não usa a rede. O jornal de outro dia é apagado.

Desde a 7.4.2, o jornal fica **só dentro do Repouso**: não entra no histórico de leitura, não muda o "último livro" (a tela inicial continua mostrando o livro de antes) e não conta nas estatísticas de leitura do KOReader. Ele tem **capa própria** (nome, data, as três primeiras manchetes e quantas notícias), que aparece na tela de bloqueio quando o Kindle bloqueia com o jornal aberto, nos modelos que mostram a capa do livro aberto (Almanaque, Capa, Leitura e outros). A capa é feita ao abrir o jornal; o bloqueio não lê nada do disco. Ao fechar o jornal, a tela é redesenhada por inteiro, sem o fantasma do texto. Desde a 7.5, ao fechar o jornal você volta à tela inicial do SimpleUI, e a retirada do histórico acha a entrada mesmo quando o caminho do arquivo foi escrito de outro jeito.

### Salvar para ler depois

**Salvar** grava a notícia como uma nota em Markdown (`AAAA-MM-DD Título.md`), com as propriedades `title`, `source`, `url`, `published`, `saved` e `tags: noticia`. Antes, uma janela pede um **comentário** opcional, que vai no topo da nota (`> [!note] Meu comentário`); para nunca perguntar, desligue **Avançado › Notícias › Pedir um comentário ao salvar**. Escolha a pasta em **Avançado › Notícias › Pasta das notícias salvas** (toque longo, com confirmação, volta ao padrão, `koreader/repouso/salvas`). Com o cofre sincronizado e sem pasta escolhida, as notícias vão para `Para ler depois` dentro do cofre e sobem para o servidor. **Salvas**, na janela das Notícias, lista as notas para ler sem internet; **Apagar** remove (com confirmação). Parágrafos que o Obsidian leria como Markdown são escapados, e voltam como eram ao reler no Kindle.

### Limpeza automática e Almanaque

- **Limpeza automática** (**Ajustes** da aba Notícias): no máximo 20 notícias por feed (10, 20 ou 40) e nada com mais de 14 dias (7, 14, 30 dias ou nunca); as 3 mais novas de cada feed sempre ficam. Textos órfãos e marcas de "lida" antigas são apagados a cada busca e, sem rede, uma vez por dia. As notícias salvas não entram na limpeza.
- **Manchetes no Almanaque** (**Ajustes** da aba Notícias ou da aba Hoje, ligado): as 3 manchetes mais novas no modelo Almanaque, vindas do que já está guardado. Um toque abre a notícia.

---

## 8. Bateria e rede

### O que o Repouso faz para poupar

- **Bloqueado, nada de rede nem de disco.** Com o aparelho acordado e parado, o Repouso prepara um "retrato" da tela de descanso (dados, capas, grifo, estatísticas, personagens). No bloqueio, só lê esse retrato da memória. O registro e os carimbos esperam o aparelho acordar para ir ao disco.
- **Wi-Fi**: downloads automáticos só com o Wi-Fi **já** ligado. O Repouso só liga o Wi-Fi quando você pede para atualizar.
- **Downloads num processo separado** (calendários, clima, tarefas, notícias, cofre), para o painel não travar. Cada download tem limite de 30 s no total; um servidor lento não prende a tela. **Atualizar** mostra a etapa ("Atualizando clima… (2 de 4)"); um toque cancela as que faltam.
- **Rede ruim**: numa falha de rede, a atualização para e diz o motivo. Com a rede falhando em despertares seguidos, a atualização automática espera 15 min, 30 min, 1 h e no máximo 2 h; a primeira resposta do servidor zera a espera, e o toque longo atualiza na hora. Se o Wi-Fi cai no meio, as etapas seguintes esperam a próxima vez.
- **Só baixa o que mudou**: agendas e feeds usam ETag e Last-Modified.
- **Pouca memória**: com pouca memória livre, as capas guardadas são descartadas; a tela de descanso usa só capas já prontas, como a pequena do livro aberto.

### Economia de bateria e modo viagem

- **Economia de bateria** (no topo do menu): **Desligada**, **Automática** (liga sozinha fora da tomada abaixo do nível escolhido, padrão 20%) ou **Sempre ligada**. Com ela, no painel: relógio de 5 em 5 minutos, refresh completo no máximo a cada hora, nada baixado em segundo plano, e o Wi-Fi que o Repouso ligou é desligado depois; procurar versão nova e baixar textos completos de notícias só na tomada.
- **Modo viagem** (no topo do menu): sem clima e sem downloads automáticos de calendários, tarefas e atualizações. A tela mostra o que já está guardado; um toque longo no painel ainda atualiza tudo.

### Janela da bateria

**Ver agora › Bateria**, **Economia de bateria › Ver consumo da bateria** ou um toque em "Bateria x%" no alto do painel: o nível, quantos dias a bateria ainda dura e o ritmo desde a última recarga (precisa de 12 h fora da tomada e 2% de queda), quanto o painel gastou aberto, o estado da economia de bateria e o nível ao fim de cada dia, em barras. Se o painel gastar 2% ou mais por hora com a economia desligada, a janela sugere ligá-la.

---

## 9. Problemas e diagnóstico

### Primeiro, teste

- **Testar configuração** (**Atualização e ajuda**): liga o Wi-Fi e consulta cada calendário, o Mindwtr e o clima, com ✓ para o que funciona e ✗ com a solução ("Calendário 2: HTTP 404 → o endereço não existe mais: confira a URL"). Não grava nada. As URLs e a chave do clima não aparecem no resultado.
- **Erros com a solução**: as mensagens de atualização dizem o que fazer ("HTTP 403 → a URL secreta pode ter mudado", "timeout → conexão lenta: chegue mais perto do roteador", "certificate → confira a data e a hora do Kindle").

### A tela de descanso não aparece ou demora

Use **Atualização e ajuda › Testes e diagnóstico › Diagnóstico da tela de descanso** logo depois de acordar o aparelho. A primeira linha é um resumo ("Resumo: tudo certo" ou o que precisa de atenção). Ele mostra:

- se outro plugin está interceptando a tela de descanso (o Repouso se põe por cima de novo no máximo 3 vezes por sessão; o Customisable Sleep Screen é avisado à parte);
- onde foi a última suspensão (livro aberto ou biblioteca) e o resultado;
- quanto tempo a tela levou, por etapa (dados, montagem, desenho, tela), e se o retrato do bloqueio estava pronto;
- o último erro, o último travamento do KOReader (do `crash.log`, sem caminhos nem títulos) e por que os personagens do X-Ray não aparecem;
- as ações rápidas do SimpleUI registradas e o estado dos downloads em processo separado.

**Medir a velocidade do bloqueio** (**Testes e diagnóstico**) monta a tela de descanso uma vez, com o tempo de cada etapa, e depois 10 vezes: média, melhor e pior caso e a memória livre. Acima de 2 segundos, sugere o que desligar.

**Bloqueio seguro.** Antes de mostrar a tela, o plugin a desenha fora da tela para pegar qualquer erro. Se falhar, mostra uma versão simples (sem capas e ícones); se ela também falhar, uma tela de emergência com a capa e o título do livro, a data, a hora do bloqueio e a bateria; em último caso, a proteção padrão do KOReader. Se o aparelho reiniciar no meio de um bloqueio, o próximo liga sozinho o **Modo seguro da tela de descanso** (sem ícones e sem capas). Desligue-o em **Testes e diagnóstico** quando quiser testar de novo.

**Para descobrir se um fechamento vem do Repouso**: **Testes e diagnóstico › Pausar a tela do Repouso até reiniciar o KOReader**. Se o KOReader continuar fechando com ela pausada, a causa está em outro lugar. Os preparos em segundo plano também podem ser pausados ali (e pausam sozinhos depois de uma queda no meio de um preparo).

**Proteção contra erros.** Toques, botões, janelas, itens do menu, ações rápidas, gestos e o relógio do painel rodam protegidos: se algo der errado, aparece "Repouso: algo deu errado, mas nada foi perdido." em vez de o KOReader fechar, e o erro fica no diagnóstico.

### Registro e relatório

- **Registro do Repouso** (**Atualização e ajuda**): os últimos eventos (início com a versão, cada bloqueio, atualizações e erros), em `koreader/repouso/.cache/repouso.log` (últimas 200 linhas).
- **Salvar relatório para enviar** (**Atualização e ajuda**, ou **Salvar relatório** no registro): grava `koreader/repouso/repouso-relatorio.txt` com versão, aparelho, memória, configurações, diagnóstico e registro. Mande esse arquivo (pelo cabo USB) em vez de fotos, junto com o `crash.log`. Endereços de calendário e do WebDAV aparecem só com o nome do servidor; senhas, a cidade e a pasta de livros não entram.
- **Cópia das configurações** (**Atualização e ajuda**): **Exportar** e **Importar** `koreader/repouso/repouso-config.lua`, para reinstalar ou trocar de Kindle. O arquivo pode ter os endereços secretos dos calendários e a chave do clima (não compartilhe); senhas não vão para ele. Importar aceita só as opções conhecidas e não executa nada do arquivo.

### Perguntas comuns

- **A hora da tela de descanso está "errada"**: ela mostra a hora em que o Kindle dormiu. É assim de propósito (e-ink suspenso não se redesenha).
- **A agenda não atualiza**: o automático só roda com o Wi-Fi já ligado. Use o toque longo no painel ou **Calendário › Atualizar agora**; veja "atualizado há…" no canto.
- **Os personagens do X-Ray não aparecem**: precisam do X-Ray com o livro já analisado; o motivo aparece no Diagnóstico ("X-Ray (21:40): …").
- **As sugestões aparecem sem capa**: abra a pasta uma vez no modo mosaico do KOReader para indexar as capas.
- **"Lista: não encontrada"** nas próximas leituras: escolha a coleção usada pelo SimpleUI em **Escolher coleção…**.
- **O Mindwtr não lê**: confira se a criptografia da sincronização está desligada no Mindwtr.

### Limitações conhecidas

- `TZID` desconhecido e sem `VTIMEZONE` no arquivo é tratado como o fuso do aparelho.
- `RRULE` com `BYWEEKNO`, `BYHOUR`, `BYMINUTE`, `BYSECOND` ou repetição por hora/minuto não é suportado: aparece só a primeira ocorrência. O diagnóstico mostra quantos eventos estão nessa situação.
- O CalDAV foi testado com respostas simuladas, não com cada servidor.
- O tempo restante do livro é uma estimativa e precisa de pelo menos 5 páginas registradas pelas Estatísticas.
- Na tela de descanso, o relógio fica parado na hora em que o aparelho dormiu.

---

## 10. Apêndice: arquivos, testes e API

### Arquivos

| Arquivo | Função |
|---|---|
| `_meta.lua` | Nome e descrição do plugin |
| `main.lua` | Configurações, tela de descanso, Dispatcher, atualização |
| `repouso_menu.lua` | O menu do plugin (partes em `repouso_menu_main.lua`, `repouso_menu_looks.lua` e `repouso_menu_help.lua`) |
| `repouso_modes.lua` | Os modos de cada tela e o Muda com a hora |
| `repouso_battery.lua`, `repouso_looks.lua`, `repouso_news.lua`, `repouso_wizard.lua`, `repouso_events.lua`, `repouso_reading.lua`, `repouso_checks.lua`, `repouso_actions.lua` | Partes do `main.lua` por assunto: bateria, modelos e tema, notícias, configuração guiada, eventos, leitura, testes de configuração e toques |
| `repouso_lock.lua` | Tela de descanso: interceptação, bloqueio seguro, diagnóstico e medição do desempenho |
| `repouso_caldav.lua` | Calendários CalDAV com usuário e senha do Armazenamento em nuvem |
| `repouso_i18n.lua`, `repouso_i18n_texts.lua`, `repouso_i18n_menu.lua` | Idioma (português, inglês, espanhol) e textos traduzidos |
| `repouso_view.lua` e `repouso_view_*.lua` | Layout: barra de cima e relógio, clima, agenda, livros, grifo e personagens, modelos da tela de descanso (Leitura, Almanaque), abas do painel |
| `repouso_screen.lua` | Painel interativo (relógio ao vivo) |
| `repouso_icsparser.lua`, `repouso_calendarstore.lua` | Leitor de iCalendar; pasta `.ics`, `calendarios.txt` e download das URLs |
| `repouso_bookadvisor.lua`, `repouso_tbr.lua` | Livro atual e sugestões; lista "Quero ler" |
| `repouso_weather.lua`, `repouso_http.lua` | Clima (Open-Meteo ou Pirate Weather); download HTTP/HTTPS e JSON |
| `repouso_extras.lua` | Estatísticas, meta diária, resumo de hoje, lembretes e grifo do dia |
| `repouso_popup.lua`, `repouso_panels*.lua` | Janelas no estilo do SimpleUI e o conteúdo de cada uma (agenda, tarefas, leitura, notícias, clima e bateria, notas, cofre, ajustes) |
| `repouso_defaults.lua`, `repouso_settings.lua` | Configurações padrão e janelas de configuração |
| `repouso_data.lua`, `repouso_xray.lua`, `repouso_context.lua` | Capas e sugestões; personagens do X-Ray; dados de cada tela |
| `repouso_simpleui.lua` | Ações rápidas do SimpleUI |
| `repouso_updater.lua` | Verificação e instalação de novas versões a partir do GitHub |
| `repouso_safe.lua` | Proteção contra erros; gravação atômica |
| `repouso_mindwtr.lua`, `repouso_mindwtr_write.lua`, `repouso_mwqueue.lua` | Tarefas do Mindwtr pelo WebDAV; gravação; fila sem Wi-Fi |
| `repouso_tasknotes.lua` | Tarefas do TaskNotes na cópia do cofre |
| `repouso_vault.lua` | Cofre do Obsidian: sincronização WebDAV nos dois sentidos |
| `repouso_sync.lua`, `repouso_bg.lua` | Downloads (calendários, clima, tarefas, notícias) com os erros explicados; processo separado |
| `repouso_vaultnav.lua`, `repouso_panels_vaultlocal.lua` | Cofre no Kindle: índice, pastas, busca, ligações, títulos, nota do dia, fixadas |
| `repouso_vaultnotes.lua`, `repouso_panels_notes.lua`, `repouso_notedraft.lua`, `repouso_markdown.lua` | Aba Notas: ler, anotar, criar, editar e excluir; rascunhos; Markdown desenhado |
| `repouso_saved.lua`, `repouso_rss.lua`, `repouso_digest.lua` | Notícias salvas; feeds RSS/Atom e cache; Jornal do dia |
| `repouso_notes.lua` | Nota do livro do Tomedown (só leitura) |
| `repouso_holidays.lua` | Feriados do Brasil |
| `repouso_log.lua`, `repouso_diag.lua`, `repouso_export.lua` | Registro próprio (`.cache/repouso.log`); diagnóstico e relatório; exportar e importar configurações |
| `repouso_plugins.lua`, `repouso_ri.lua` | "Dos seus plugins"; Reading Insights (só leitura) |
| `icons/` | Ícones (SVG) |
| `tests/` | Testes automáticos (não são necessários no Kindle) |

As configurações ficam em `koreader/settings/repouso.lua`; calendários, caches e notícias salvas, em `koreader/repouso/`.

### Testes

Os testes rodam fora do Kindle, com LuaJIT e luafilesystem, usando imitações dos módulos do KOReader:

```sh
cd repouso.koplugin
luajit tests/run_all.lua            # todos
luajit tests/run_all.lua test_ics   # só um arquivo
```

Eles cobrem o leitor de `.ics` (repetições e fusos), calendários e etiquetas, estatísticas, janelas, atualização do plugin, metas, lembretes, temas, Mindwtr e TaskNotes, cofre e sincronização, notícias, o layout (centenas de combinações de opções precisam caber em 600×800), a interceptação da tela de descanso, os modelos, o bloqueio sem disco nem rede, o relatório sem dados privados e as traduções (todo texto marcado tem inglês e espanhol). O GitHub Actions roda os testes em três fusos horários a cada mudança.

Para conferir o plugin contra uma versão do KOReader, aponte `KOREADER_SRC` para uma cópia do código-fonte do KOReader: o teste `test_koreader_api` lê esse código (não executa nada) e confere se todos os módulos e funções que o Repouso usa existem. Sem a variável, ele é pulado.

```sh
KOREADER_SRC=~/koreader luajit tests/run_all.lua test_koreader_api
```

### API para outros plugins e patches (`PluginShare.repouso`)

```lua
local PluginShare = require("pluginshare")
PluginShare.repouso.show()                 -- abre o painel
PluginShare.repouso.build("standby")       -- widget de tela cheia
PluginShare.repouso.getEvents()            -- lista de eventos
PluginShare.repouso.getWeather()           -- previsão em cache
PluginShare.repouso.getSuggestions()       -- lista de livros sugeridos
```

A API interna do SimpleUI não é usada (não é documentada e muda entre versões): a integração usa só mecanismos públicos do KOReader.

As referências e os créditos estão em [creditos.md](creditos.md).
