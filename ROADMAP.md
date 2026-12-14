# Implementação do roadmap — TabajaraZip 2.6.1

| Etapa proposta | Implementado |
| --- | --- |
| 1.2 Base | Trabalho em segundo plano, progresso por fases/percentual do motor, cancelamento, cópia de trabalho temporária, teste antes da substituição do original |
| 1.3 Navegação | Arrastar para dentro/fora, renomear, criar pastas, mover, buscar, ordenar, tamanho/data/comprimido/taxa, atalhos e menu de contexto |
| 1.4 Prévia e edição | Imagens/PDF/texto, Quick Look no app, edição externa com importação das mudanças, editor UTF-8 |
| 1.5 Documento | Salvar/Salvar como, alterações pendentes, desfazer/refazer até salvar, políticas de conflito |
| 2.0 Motor | Índice sob demanda, extração seletiva, atualização incremental de ZIP/7z não criptografados, ZIP64, níveis de compressão |
| 2.1 Formatos | Leitura RAR/7z/TAR/ZIP e formatos adicionais do 7-Zip; gravação ZIP/7z/TAR/TGZ/TBZ2/TXZ; ZipCrypto em ZIP e AES-256 em 7z |
| 2.2 Integração | Serviços do Finder, extensão Quick Look incluída, recentes, compactar/extrair em lote, configurações salvas |
| 3.0 Avançado | Segmentos binários e reunião, conversão, filtros, App Intents para Atalhos, CLI e recuperação de ZIP |

## Limites explícitos

- Cria RAR5 com o motor RAR oficial externo e volumes nativos ZIP/7z/RAR. Não cria RAR4 nem gera/repara registros ou volumes de recuperação RAR. A recuperação implementada é de ZIP e não reconstrói dados perdidos.
- A extensão Quick Look e a descoberta das ações no sistema dependem do registro/ativação pelo macOS. Os testes das ações verificam também a execução do código, independentemente da interface do Atalhos.
- O modo direto mantém a cópia temporária de segurança. Não há promessa de edição sem espaço adicional em disco.
- Arquivos 7z sólidos e conversões podem exigir recompressão. Criptografia reconstrói o arquivo completo.
- Desfazer é mantido na sessão até salvar. A recuperação de sessões foi removida a pedido do usuário; alterações não salvas são descartadas ao sair.

## Atualizações de interface

- Toolbar AppKit com paleta nativa, três modos de exibição, espaçadores, restauração do padrão e persistência.
- Ícone novo com prensa e pacote, incluindo representações Retina.
- Sidebar removida; recentes acessíveis pelo menu Arquivo.
- Opções do arquivo disponível somente para um arquivo aberto ou novo em criação.

## Usabilidade 2.3

- Nome TabajaraZip no aplicativo, executável, menus e instalação.
- Promessas nativas para arrastar arquivos, pastas e seleção múltipla ao Finder.
- Histórico voltar/avançar, breadcrumbs e atalhos de navegação.
- Extração rápida e memória do último destino escolhido.
- Comparação de conflitos com tamanho/data, escolha por item e aplicar aos demais.
- Coluna de alterações e lista de removidos com restauração.
- Cópias em blocos canceláveis e rollback de extrações.
- Ações úteis nos recentes e identificação dos indisponíveis, sem favoritos.

## Preferências 2.4

- Sete abas nativas: Geral, Aparência, Navegação, Extração, Compactação, Edição e Avançado.
- Preferências persistentes com efeitos no documento, na lista, na extração e na edição externa.
- Memória de ordenação e larguras; reabertura do último arquivo salvo.
- Pasta temporária e limites de prévia configuráveis.
- Restaurar padrões com confirmação, preservando arquivos e recentes.

## Janelas e visualização 2.5

- Gerenciador de janelas nativas, documentos independentes, comandos direcionados à janela ativa.
- Eventos de abertura do Finder abrem novas janelas; arquivo já aberto é focado sem duplicação.
- Lista, árvore expansível, colunas e grade de ícones no seletor da toolbar.
- Resumo de removidos com toda a linha clicável.
- Cópia de teste isolada encerrada; testes posteriores não geram ícone no Dock.

## RAR5 e volumes nativos — 2.6.1

- Criação/conversão RAR5, senha com AES-256, compressão e filtros.
- Volumes nativos em ZIP, 7z e RAR, incluindo numeração RAR com mais de dez partes.
- Verificação de todo o conjunto antes de publicar, cancelamento e reversão das partes já movidas em caso de falha.
- Conjuntos existentes preservados; alterações exigem outro nome. Segmentação binária antiga permanece separada.
- Motor RAR externo selecionável em Ajustes → Avançado; executável proprietário não acompanha o app nem o repositório.

## TAR comprimido: Gzip, Bzip2 e XZ (próxima versão)

- `.tar.gz`/`.tgz`, `.tar.bz2`/`.tbz2`/`.tbz` e `.tar.xz`/`.txz` tratados como `tgz`, `tbz2` e `txz` em abrir, listar, extrair, compactar, converter e salvar.
- Salvar um `.tar.gz`/`.tar.bz2`/`.tar.xz` aberto grava no próprio arquivo, sem forçar Salvar como; o nome sugerido mantém o sufixo longo e o painel o aceita.
- Pasta de extração, extração em lote e "Manter ambos" tratam o sufixo composto como uma extensão só (`fotos.tar.xz` → `fotos`, `copia (2).tar.bz2`).
- Reconhecido como TAR também quando o cabeçalho gzip guarda outro nome (ex.: `x.tgz`, gerado pelo Python); se o conteúdo não for TAR, abre como membro do compressor.
- TAR interno de 4 GiB ou mais em gzip: o tamanho do gzip (ISIZE, módulo 2³²) não é mais usado como esperado.
- CLI: `list` mostra os membros do TAR interno; `create`/`convert` sem `--format` usam o formato do nome do destino.
- Quick Look declara `org.gnu.gnu-zip-tar-archive`, gzip, bzip2 e xz e abre o TAR interno; tipos de documento incluem `org.gnu.gnu-zip-tar-archive`.
