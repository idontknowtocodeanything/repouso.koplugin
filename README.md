# Repouso — tela de descanso para KOReader

Plugin para KOReader que transforma a tela de descanso e a proteção de tela num painel do dia: hora, agenda, clima, tarefas e livros. Pensado para o **Kindle Basic 3** (600×800), funciona em outros aparelhos com KOReader. Tudo em português, sem conta nem servidor próprio.

## Recursos

- **Relógio e data** por extenso; na proteção de tela, "bloqueado às 21:47"
- **Agenda** de calendários `.ics` (arquivos ou URLs, como o endereço iCal secreto do Google Agenda), com feriados nacionais, lembrete "Em 10 min · Reunião" e resumo "3 eventos hoje · próximo 14:00"
- **Clima** atual, previsão de vários dias e das próximas horas, avisos de calor, frio e UV (Open-Meteo, sem chave; ou Pirate Weather)
- **Tarefas do Mindwtr** (WebDAV, só leitura): foco, prazos de hoje, listas e projetos
- **Livros**: o que você está lendo, com capa e progresso, e sugestões das próximas leituras (lista "Quero ler" do SimpleUI ou do histórico)
- **Estatísticas de leitura**: meta diária, dias seguidos, tempo para terminar o livro e a meta da semana na proteção de tela
- **Contagem regressiva** ("Viagem · faltam 12 dias") e **resumo da manhã** com o dia em letras grandes
- **Janelas de toque**: clima, agenda, evento, tarefa, projetos e leitura da semana, também a partir da proteção de tela
- **Temas** claro, escuro, automático pelo horário ou pelo pôr do sol
- **Painel pessoal fora da leitura**: faixa da semana, mês inteiro num toque e abertura automática ao fechar o livro (desligada com o SimpleUI)
- **Modo viagem** (sem clima nem downloads) e **modo foco de leitura**
- **Atualização pelo próprio plugin**, com as novidades antes de instalar
- **Exportar e importar** as configurações
- Leve para o Kindle: dados guardados em cache, só o relógio é atualizado a cada minuto e nenhum erro fecha o KOReader

## Imagens

![Tela de descanso, tema claro](docs/preview-kindle.png) ![Tela de descanso, tema escuro](docs/preview-kindle-escuro.png)

![Janela do clima](docs/popup-clima.png) ![Janela da agenda](docs/popup-agenda.png) ![Janela de tarefas](docs/popup-tarefas.png) ![Detalhes de uma tarefa](docs/popup-tarefa-detalhes.png) ![Projetos do Mindwtr](docs/popup-projetos.png) ![Leitura da semana](docs/popup-semana.png)

## Instalação

1. Baixe o repositório (**Code › Download ZIP**), descompacte e renomeie a pasta para `repouso.koplugin`.
2. Copie essa pasta para `koreader/plugins/` no Kindle, pelo USB (a pasta `tests` pode ser apagada).
3. Reinicie o KOReader. O menu fica em **Ferramentas › Repouso (dashboard)**.
4. Abra **Repouso › Configuração guiada…** para escolher a cidade, os calendários e as tarefas.

Para atualizar depois: **Repouso › Atualização e ajuda › Atualizar plugin**. Calendários e configurações ficam fora da pasta do plugin e não são apagados.

O guia completo, com todas as opções, está em [docs/manual.md](docs/manual.md). As mudanças de cada versão estão em [NOVIDADES.md](NOVIDADES.md).
