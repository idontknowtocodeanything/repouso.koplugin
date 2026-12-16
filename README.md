# Repouso — tela de descanso e painel para KOReader

O Repouso transforma o Kindle bloqueado numa **tela de descanso calma**: a data, o tempo, o próximo compromisso, o livro em leitura e um grifo seu, desenhados uma vez e parados, sem gastar bateria. Quando você pede, o **painel** abre com abas (Hoje, Semana, Tarefas, Notas, Notícias) para resolver em poucos toques o que a tela de descanso mostrou: ver a agenda, marcar uma tarefa, anotar na nota do dia, ler uma notícia salva.

Pensado para o **Kindle Basic 3** (600×800, e-ink), funciona em outros aparelhos com KOReader. Em português (também inglês e espanhol), sem conta nem servidor próprio.

**Requisitos**: KOReader instalado no Kindle (com jailbreak). Opcionais: SimpleUI, Obsidian com um servidor WebDAV, Mindwtr, RSS Reader e os plugins citados em [docs/creditos.md](docs/creditos.md). Em Kindles com ofertas especiais (propaganda), o sistema mostra o anúncio no lugar da tela de descanso; o painel funciona.

![Tela de descanso, modelo Completa](docs/descanso-completa.png) ![Tela de descanso, modelo Almanaque](docs/descanso-almanaque.png) ![Painel, página Hoje](docs/preview-kindle.png) ![Página Notas](docs/painel-notas.png)

*Tela de descanso (Completa e Almanaque), painel na aba Hoje e aba Notas. As imagens usam dados de exemplo (livros, nomes e agenda inventados). Mais imagens no [manual](docs/manual.md).*

## Instalação

1. Baixe o repositório (**Code › Download ZIP**), descompacte e renomeie a pasta para `repouso.koplugin`.
2. Pelo cabo USB, copie a pasta para `koreader/plugins/` no Kindle (a pasta `tests` pode ser apagada).
3. Reinicie o KOReader. O menu fica em **Ferramentas › Repouso (dashboard)** (com o SimpleUI, onde ele agrupa os plugins).

Para atualizar depois: **Repouso › Atualização e ajuda › Atualizar plugin**. Configurações, calendários e notas ficam fora da pasta do plugin e não são apagados; dá para **voltar à versão anterior** sem internet.

## Primeiros passos

1. **Repouso › Configuração guiada…**: cidade do clima, calendário, tarefas do Mindwtr e fonte do clima, um passo de cada vez (toque só nos que você usa).
2. **Calendário**: cole a URL iCal (por exemplo, o endereço secreto do Google Agenda) em **Repouso › Avançado › Agenda e tarefas › Calendário › Adicionar URL…**, ou ponha as URLs no arquivo `koreader/repouso/calendarios.txt` pelo cabo.
3. **O que aparece**: escolha o **Modelo da tela de descanso** e o **Modelo do painel** no topo do menu (Completo, Leitura, Agenda, Almanaque, Capa, Grifo ou Muda com a hora).
4. **Bloqueie o Kindle** para ver a tela de descanso, ou use **Atualização e ajuda › Ver a tela de descanso agora**.
5. **Abra o painel** por **Repouso › Abrir o painel**, por um gesto (`Repouso: painel`) ou pela ação rápida "Repouso" do SimpleUI.

## O que ele faz

- **Tela de descanso** em seis modelos (Completa, Leitura, Capa, Agenda, Grifo do dia e Almanaque), com "bloqueado às 21:47" para não parecer a hora atual
- **Agenda** de calendários `.ics` e CalDAV, com feriados do Brasil, lembrete "Em 10 min · Reunião", semana e mês inteiro num toque
- **Clima** (Open-Meteo sem chave, ou Pirate Weather): agora, próximas 12 horas, vários dias e avisos de calor, frio e UV
- **Tarefas** do **Mindwtr** (WebDAV) ou do **TaskNotes** (Obsidian): marcar como feita, adiar e criar, também sem Wi-Fi
- **Cofre do Obsidian no Kindle**: sincronizado com WebDAV nos dois sentidos, navegável sem Wi-Fi, com busca, nota do dia, títulos e [[ligações]]; anotar e marcar caixas de tarefa com um toque
- **Livros**: o livro em leitura com capa e progresso, sugestões das próximas leituras, estatísticas e metas
- **Notícias (RSS)** dos grupos do plugin RSS Reader, com texto completo para ler sem internet, Jornal do dia e notícias salvas como notas
- **Dos seus plugins**: personagens do X-Ray, grifos do Page Scrubber, nota do livro do Tomedown, Reading Insights e AI Assistant (só leitura)
- **Temas** claro, escuro, pelo modo noturno, pelo pôr do sol ou por horário
- **Diagnóstico**, registro e relatório sem dados privados, para quando algo não sai como esperado

O guia completo, organizado por tarefa, está em [docs/manual.md](docs/manual.md). As mudanças recentes estão em [NOVIDADES.md](NOVIDADES.md) e as antigas em [docs/historico.md](docs/historico.md).

## Privacidade

- Nada sai do Kindle além dos pedidos às fontes que você configurou (calendários, clima, WebDAV, feeds, GitHub para atualizar).
- Senhas do WebDAV e do CalDAV ficam no **Armazenamento em nuvem** do KOReader; o Repouso lê na hora e não guarda cópia (a não ser a senha do Mindwtr "configurado à mão").
- URLs secretas de calendário e a chave do clima nunca aparecem na tela, no registro nem no relatório. Trate a URL iCal como uma senha.

## Bateria

- **Bloqueado, o Repouso não usa rede nem grava no disco**: a tela de descanso só lê o que foi preparado com o aparelho acordado.
- Downloads automáticos só com o Wi-Fi **já** ligado; o Repouso não liga o Wi-Fi sozinho (só quando você pede para atualizar).
- **Economia de bateria** (no topo do menu): relógio do painel de 5 em 5 minutos, menos refresh completo, nada em segundo plano. **Modo viagem**: sem clima nem downloads.

## Créditos e referências

O Repouso conversa com outros projetos e aproveita ideias deles, sem trazer código de nenhum. A lista completa, com os links no GitHub, e a licença dos ícones estão em [docs/creditos.md](docs/creditos.md).

Ícones: [Solar Icons](https://icon-sets.iconify.design/solar/), de 480 Design, sob a licença [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
