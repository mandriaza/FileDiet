<p align="center"><img src="docs/icon.png" width="128" alt="Ícone do FileDiet"></p>

# FileDiet

App para macOS que mostra o que ocupa a categoria **Dados do Sistema**
(Ajustes do Sistema → Geral → Armazenamento).

Nesta versão ele **só analisa, não apaga nada**:

- mede caches, logs, temporários, swap, Xcode, simuladores, backups de iPhone,
  dados de apps e caches de desenvolvimento (npm, Cargo, Gradle, Maven);
- ordena por tamanho e marca cada item como *Seguro*, *Cuidado* ou *Não mexer*;
- detalha as maiores subpastas e abre cada uma no Finder;
- conta os snapshots locais do Time Machine;
- exporta o relatório em Markdown.

Pastas sem permissão de leitura aparecem com um cadeado e o tamanho fica parcial.
Para medir tudo, dê **Acesso Total ao Disco** ao FileDiet em
Ajustes do Sistema → Privacidade e Segurança.

## Compilar

Precisa só das Command Line Tools (não precisa do Xcode). macOS 14 ou mais novo.

```sh
./build.sh
open build/FileDiet.app
```

O ícone é gerado por `swift Tools/make-icon.swift --preview docs/icon.png`.

Próximos passos no [PLANO.md](PLANO.md).
