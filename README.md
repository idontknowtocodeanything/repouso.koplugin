# Repouso

Tela de descanso e painel do dia para o [KOReader](https://github.com/koreader/koreader), feitos para e-ink. Em português, inglês e espanhol.

- **Bloqueado**, o Kindle mostra a data, o clima, a agenda e o livro em leitura, numa tela parada que não gasta bateria.
- **Quando você pede**, o painel abre com as abas Hoje, Semana, Tarefas, Notas e Notícias.

| Tela de descanso | Painel | Notas |
|---|---|---|
| ![Data, clima, agenda e livros com capa](docs/descanso-completa.png) | ![Relógio, clima, agenda, livros e as abas embaixo](docs/preview-kindle.png) | ![Lista de notas e a nota escolhida embaixo](docs/painel-notas.png) |

*Imagens com dados inventados.*

## O que faz

| | |
|---|---|
| **Agenda** | calendários `.ics` e CalDAV, feriados do Brasil e lembretes |
| **Clima** | agora, as próximas horas e os próximos dias, com avisos de calor, frio e UV |
| **Tarefas** | Mindwtr ou TaskNotes: criar, editar, adiar e concluir, também sem Wi-Fi |
| **Notas** | cofre do Obsidian por WebDAV e um caderno para escrever com o dedo, sincronizado nos dois sentidos com o Ink Away |
| **Notícias** | os feeds do RSS Reader, com o texto completo para ler sem internet |
| **Livros** | leitura atual, sugestões, estatísticas e grifos |
| **Bookshelf** | nove cartões que se ajustam ao tamanho da estante |
| **Relógio de mesa** | a hora na tela toda, em pé ou em paisagem, com o dia, Pomodoro e nota à mão |
| **Extras** | contagem regressiva e tema escuro |

Tudo é opcional: use só o que quiser.

## Instalação

1. Baixe em **Code › Download ZIP**, descompacte e renomeie a pasta para `repouso.koplugin`.
2. Copie a pasta para `koreader/plugins/` no Kindle e reinicie o KOReader.
3. Abra **Ferramentas › Repouso (dashboard) › Configuração guiada…**.

Para atualizar: **Repouso › Atualização e ajuda › Procurar atualização**. Dá para voltar à versão anterior, e os seus dados não são apagados.

Feito e ajustado para o Kindle Basic 3 (600×800, toque). Em Kindles com propaganda, o sistema mostra o anúncio no lugar da tela de descanso; o painel funciona.

## Bateria e privacidade

- Bloqueado, não usa rede nem disco. Os downloads automáticos esperam o Wi-Fi já ligado.
- Só fala com as fontes que você configurou: calendários, clima, WebDAV, feeds e o GitHub, para atualizar.
- Endereços secretos e chaves não aparecem na tela nem nos relatórios.
- Um servidor cujo certificado HTTPS deixa de conferir não recebe a sua senha.

## Documentação

[Manual](docs/manual.md) · [Novidades](NOVIDADES.md) · [Histórico](docs/historico.md) · [Créditos completos](docs/creditos.md)

Testes, fora do Kindle: `luajit tests/run_all.lua` ([detalhes](docs/manual.md#testes)).

## Referências

O Repouso usa ideias destes projetos e conversa com alguns deles, sem copiar código:

- **Base e desenho:** [KOReader](https://github.com/koreader/koreader), [LuaSec](https://github.com/lunarmodules/luasec) e [LuaSocket](https://github.com/lunarmodules/luasocket), [EinkDashboard](https://einkdashboard.com), [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin), [Solar Icons](https://icon-sets.iconify.design/solar/) (480 Design, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)).
- **Integrações:** [Bookshelf](https://github.com/AndyHazz/bookshelf.koplugin) (AndyHazz), [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin) (Emir Devlet Ertörer, MIT), [RSS Reader](https://github.com/omer-faruq/rssreader.koplugin), [Obsidian](https://obsidian.md), [TaskNotes](https://github.com/callumalpass/tasknotes), [Mindwtr](https://github.com/dongdongbh/Mindwtr).
- **Clima:** [Open-Meteo](https://open-meteo.com), [Pirate Weather](https://pirateweather.net).
