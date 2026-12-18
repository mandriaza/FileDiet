# Erros e lições

## 2026-12-18 — Duas cópias do FileDiet no Launchpad
- **O que houve:** a cópia de teste `build/FileDiet.app` apareceu no Launchpad ao lado da instalada.
- **Causa:** rodei o `--scan` direto de dentro do `.app` de build/ e, pior, o Spotlight indexa `build/` e
  registra o app de novo sozinho em menos de 30 s, mesmo depois do `lsregister -u` do `build.sh`
  (o `lsregister` mostra "from spotlight"). `.metadata_never_index` não adianta.
- **Como evitar:** o app compilado fica em `build/app.noindex/` (o Spotlight ignora pastas `.noindex`);
  o modo sem janela roda por `Tools/scan.sh`, que copia só o executável para fora do `.app`. Regra do dono:
  nunca duas cópias no Launchpad, nem em teste.
