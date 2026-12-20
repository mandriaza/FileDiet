# FileDiet

- Antes de fechar passo (commit): rodar `./build.sh` e `./Tools/testes.sh` (17 testes XCTest, sem janela, só pastas temporárias); falha de teste não vai para a main.
- Teste nunca manda caminho real para a Lixeira nem apaga fora de pasta temporária própria.
- `actool` só com caminho absoluto (ver `docs/erros-e-licoes.md`).
