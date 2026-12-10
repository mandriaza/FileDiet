<p align="center">
  <img src="docs/banner.png" width="100%" alt="FileDiet: libere espaço no seu Mac, sem mistério">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white" alt="macOS 14 ou mais novo">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/SwiftUI-nativo-0A84FF" alt="SwiftUI nativo">
  <a href="https://github.com/mandriaza/FileDiet/releases/latest"><img src="https://img.shields.io/badge/vers%C3%A3o-0.2.0-34C77B" alt="Versão 0.2.0"></a>
</p>

<p align="center">
  <b>Descubra o que está enchendo o seu Mac e libere espaço com segurança.</b><br>
  Caches, restos de apps desinstalados, arquivos esquecidos e pastas que cresceram demais, num app nativo, leve e em português.
</p>

---

## Recursos

O FileDiet reúne cinco ferramentas numa só janela. Nada é apagado sem você ver e confirmar.

### Escaneamento rápido

- Um clique mede caches, logs, temporários e restos de desenvolvimento em poucos segundos.
- Resume o lixo encontrado, a maior categoria e o espaço livre no disco.
- **Limpar agora** leva para a Lixeira só o que é marcado como *Seguro*.
- Atalhos para os outros módulos quando você quiser ir além.

<p align="center"><img src="docs/screenshots/escaneamento-rapido.png" width="900" alt="Escaneamento rápido"></p>

### Limpeza do sistema

- Categorias detalhadas: caches e logs de apps, Xcode (DerivedData, Archives, simuladores, suporte a aparelhos), caches de npm, Cargo, Gradle e Maven, backups e atualizações de iPhone/iPad, Lixeira.
- Cada item recebe um selo **Seguro**, **Cuidado** ou **Não mexer**; só os seguros vêm marcados.
- Abra uma categoria para escolher subpasta por subpasta, ou mostre qualquer uma no Finder.
- Mostra também o que fica fora do alcance (swap, pastas do sistema, dados de apps) e os snapshots locais do Time Machine, só para informar.

<p align="center"><img src="docs/screenshots/limpeza.png" width="900" alt="Limpeza do sistema"></p>

### Desinstalador

- Lista os apps de `/Applications` e `~/Applications` com tamanho e data do último uso.
- Busca por nome ou bundle id, ordena por nome, tamanho ou último uso e filtra os sem uso há 6+ meses.
- Encontra as sobras em `~/Library` (caches, preferências, containers, dados de apps…) e deixa você escolher o que sai.
- **Sobras órfãs**: restos de apps que você já apagou. Apps da Apple e o próprio FileDiet ficam protegidos.

<p align="center"><img src="docs/screenshots/desinstalador.png" width="900" alt="Desinstalador"></p>

### Grandes e antigos

- Procura arquivos acima de 50 MB, 100 MB, 500 MB ou 1 GB na pasta pessoal ou em qualquer pasta.
- Agrupa por tipo (vídeos, instaladores, compactados, áudio, documentos) e mostra o último acesso.
- Filtra os sem abrir há 6+ meses ou 1+ ano e destaca bons candidatos: instaladores esquecidos em Downloads e possíveis duplicados.
- Pré-visualização com Quick Look antes de decidir.

<p align="center"><img src="docs/screenshots/grandes-e-antigos.png" width="900" alt="Grandes e antigos"></p>

### Mapa do disco

- Gráfico radial das pastas por tamanho, da pasta pessoal, do disco inteiro ou de uma pasta escolhida.
- Clique para entrar nas pastas e volte pela trilha no topo.
- Lista ao lado com tamanho e porcentagem de cada item; marque o que quiser mandar para a Lixeira.

<p align="center"><img src="docs/screenshots/mapa-do-disco.png" width="900" alt="Mapa do disco"></p>

> As capturas usam dados reais de um Mac; a de *Grandes e antigos* aponta para uma pasta de demonstração.

## Segurança em primeiro lugar

- **Tudo vai para a Lixeira**, sempre depois de uma confirmação que lista o que vai sair e quanto espaço libera. Dá para desfazer pelo Finder. A única remoção definitiva é esvaziar a própria Lixeira, e o aviso deixa isso claro.
- **Caminhos protegidos**: pastas do sistema (`/System`, `/usr`, `/Library`…) e as pastas principais do usuário (Documentos, Mesa, Downloads, `~/Library`…) são recusadas, mesmo que algum módulo peça.
- **Nada exige senha de administrador.** O que precisaria de `sudo` aparece desabilitado, com o motivo.
- Pastas sem permissão de leitura são sinalizadas e o tamanho aparece como parcial, em vez de um número errado.

## Instalação

<img src="docs/icon.png" width="96" align="right" alt="Ícone do FileDiet">

1. Baixe o `.zip` da [versão mais recente](https://github.com/mandriaza/FileDiet/releases/latest) e descompacte.
2. Arraste o **FileDiet.app** para a pasta Aplicativos.
3. O app é para Macs com **Apple Silicon** e **macOS 14 ou mais novo**.
4. Como ele não é notarizado pela Apple, o macOS bloqueia a primeira abertura. Tente abrir uma vez e depois vá em
   **Ajustes do Sistema → Privacidade e Segurança** e clique em **Abrir Mesmo Assim**.
5. Para medir tudo (inclusive a Lixeira e caches de outros apps), dê **Acesso Total ao Disco** ao FileDiet em
   **Ajustes do Sistema → Privacidade e Segurança → Acesso Total ao Disco** e reabra o app.

## Compilar do código

Precisa só das **Command Line Tools** (`xcode-select --install`), sem Xcode.

```sh
./build.sh
open build/FileDiet.app
```

O `build.sh` compila com `swiftc` e monta `build/FileDiet.app` assinado ad-hoc.

Para regerar o ícone e o banner:

```sh
cat Tools/IconArt.swift Tools/make-icon.swift | swift - --preview docs/icon.png   # Resources/AppIcon.icns + prévia
cat Tools/IconArt.swift Tools/make-banner.swift | swift -                         # docs/banner.png
```

## Como funciona

App nativo em Swift 6 e SwiftUI, sem dependências. Os tamanhos vêm de `totalFileAllocatedSize`, o espaço realmente ocupado em disco.

```
Sources/
├── Core/          base comum: tema, medição de pastas, FileOps (Lixeira, caminhos protegidos)
├── Shell/         janela principal e barra lateral
├── Cleanup/       Escaneamento rápido e Limpeza do sistema (catálogo de categorias, varredura, limpeza)
├── Uninstaller/   lista de apps, busca de sobras e órfãs
├── LargeFiles/    varredura de arquivos grandes, filtros e agrupamento
└── DiskMap/       árvore de pastas e gráfico radial
Tools/             geradores do ícone e do banner
```

## Roteiro

- [x] v0.1: análise só leitura, lista por tamanho, Finder e exportação em Markdown.
- [x] v0.2: os cinco módulos, ícone novo, README com capturas de tela.
- [ ] Medição e limpeza com senha de administrador para as pastas do sistema.
- [ ] Mais módulos: itens de início de sessão, manutenção (DNS, Spotlight), privacidade.
- [ ] Relatório periódico comparando com o anterior e alerta quando algo crescer além de um limite.

Detalhes e decisões de projeto no [PLANO.md](PLANO.md).
