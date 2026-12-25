# Repouso

Tela de descanso e painel do dia para o [KOReader](https://github.com/koreader/koreader), feitos para e-ink. Em português, inglês e espanhol (algumas explicações longas do menu ficam em português).

- **Bloqueado**, o Kindle mostra a data, o clima, a agenda e o livro em leitura, numa tela parada que não gasta bateria.
- **Quando você pede**, o painel abre com as abas Hoje, Semana, Tarefas, Notas e Notícias.

| Tela de descanso | Painel | Notas |
|---|---|---|
| ![Data, clima, agenda e livros com capa](docs/descanso-completa.png) | ![Relógio, clima, agenda, livros e as abas embaixo](docs/preview-kindle.png) | ![Lista de notas e a nota escolhida embaixo](docs/painel-notas.png) |

*Imagens com dados inventados.*

## O que faz

- **Agenda:** calendários `.ics` e CalDAV, feriados e lembretes.
- **Clima:** agora, as próximas horas e os próximos dias, com avisos de calor, frio e UV.
- **Tarefas:** do Mindwtr (criar, editar, adiar e concluir) ou do TaskNotes (criar e concluir), também sem Wi-Fi.
- **Notas:** no Kindle ou no cofre do Obsidian por WebDAV, com texto e desenho na mesma nota, e um caderno para escrever com o dedo ou a caneta, que sincroniza com o Ink Away.
- **Notícias:** os feeds do RSS Reader, para ler sem internet.
- **Livros:** leitura atual, sugestões, metas e grifos.
- **Receitas:** enviadas do celular pelo Wi-Fi, com um código na tela, e um modo para cozinhar passo a passo.
- **Relógio de mesa:** a hora na tela toda, com Pomodoro e nota à mão.
- **Jogos:** Sudoku, Tabela de Schulte e um catálogo de jogos de outros repositórios.
- **Bookshelf:** nove cartões para a estante.

Tudo é opcional: use só o que quiser.

## Instalação

1. Baixe em **Code › Download ZIP**, descompacte e renomeie a pasta para `repouso.koplugin`.
2. Copie a pasta para `koreader/plugins/` no Kindle e reinicie o KOReader.
3. Abra **Ferramentas › Repouso (dashboard) › Configuração guiada…**.

Para atualizar: **Repouso › Atualização e ajuda › Procurar atualização**. Dá para voltar à versão anterior, e os seus dados não são apagados.

Feito e ajustado para o Kindle Basic 3 (600×800, toque). Em Kindles com propaganda, o sistema mostra o anúncio no lugar da tela de descanso; o painel funciona.

## Bateria e privacidade

Bloqueado, o Repouso não usa rede nem disco. Ele só fala com as fontes que você configurou e com o GitHub, para atualizar. Senhas e endereços secretos não aparecem na tela nem nos relatórios.

## Documentação

[Manual](docs/manual.md) · [Novidades](NOVIDADES.md) · [Histórico](docs/historico.md) · [Créditos](docs/creditos.md)

## Referências

O Repouso usa ideias destes projetos e conversa com alguns deles, sem copiar código:

- **Base e desenho:** [KOReader](https://github.com/koreader/koreader), [LuaSec](https://github.com/lunarmodules/luasec) e [LuaSocket](https://github.com/lunarmodules/luasocket), [EinkDashboard](https://einkdashboard.com), [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin), [Solar Icons](https://icon-sets.iconify.design/solar/) (480 Design, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)).
- **Integrações:** [Bookshelf](https://github.com/AndyHazz/bookshelf.koplugin) (AndyHazz), [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin) (Emir Devlet Ertörer, MIT), [RSS Reader](https://github.com/omer-faruq/rssreader.koplugin), [Obsidian](https://obsidian.md), [TaskNotes](https://github.com/callumalpass/tasknotes), [Mindwtr](https://github.com/dongdongbh/Mindwtr), [Storefront](https://github.com/ultimatejimmy/storefront.koplugin) (o catálogo de plugins, para reconhecer os jogos).
- **Receitas:** [schema.org/Recipe](https://schema.org/Recipe) (como os sites descrevem a receita), [recipe-scrapers](https://github.com/hhursev/recipe-scrapers), [HTTP Shortcuts](https://github.com/Waboodoo/HTTP-Shortcuts) e [Koofr](https://app.koofr.net/help/webdav) (envio de fora de casa). A ideia de receber pelo Wi-Fi com um código na tela vem do Ink Away.
- **Jogos do catálogo:** baixados de cada repositório, com o autor e a licença, em [docs/creditos.md](docs/creditos.md#jogos-do-catálogo).
- **Clima:** [Open-Meteo](https://open-meteo.com), [Pirate Weather](https://pirateweather.net).
