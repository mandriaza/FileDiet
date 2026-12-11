import Foundation

// Troca do app: um script de shell espera o FileDiet fechar, coloca a versão nova no lugar (já conferida
// de novo depois de copiada), põe a antiga na Lixeira e reabre o app.

enum UpdaterInstaller {
    struct Plan: Sendable {
        /// Onde o app em execução está.
        let currentPath: String
        /// Onde a versão nova vai ficar.
        let target: String
        /// O app roda de fora de /Applications (ex.: pasta build/): a versão nova vai para /Applications.
        let outsideApplications: Bool
        /// A pasta de destino não é gravável pelo usuário: precisa de administrador.
        let needsAdmin: Bool
    }

    static let defaultTarget = "/Applications/FileDiet.app"

    static func plan(currentPath: String = Bundle.main.bundlePath) -> Plan {
        let fm = FileManager.default
        let current = (currentPath as NSString).standardizingPath
        let parent = (current as NSString).deletingLastPathComponent
        let userApps = fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path
        let inApplications = (parent == "/Applications" || parent == userApps) && current.hasSuffix(".app")
        let target = inApplications ? current : defaultTarget
        let targetParent = (target as NSString).deletingLastPathComponent
        let needsAdmin = !fm.isWritableFile(atPath: targetParent)
            || (fm.fileExists(atPath: target) && !fm.isWritableFile(atPath: target))
        return Plan(currentPath: current, target: target, outsideApplications: !inApplications, needsAdmin: needsAdmin)
    }

    /// Versão (CFBundleShortVersionString) de um FileDiet já instalado em `path`, se houver.
    static func installedVersion(at path: String) -> UpdaterVersion? {
        let url = URL(fileURLWithPath: path).appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: url),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        return (info["CFBundleShortVersionString"] as? String).flatMap(UpdaterVersion.init)
    }

    /// Script de instalação. Argumentos:
    /// 1 PID a esperar · 2 app novo verificado · 3 destino · 4 Lixeira · 5 requisito designado ·
    /// 6 arquivo de log · 7 reabrir ("user", um UID numérico quando roda como root, ou "none") ·
    /// 8 pasta temporária a apagar no fim · 9 versão esperada (CFBundleShortVersionString exato).
    /// Nada é apagado na pasta de destino: a troca é feita com renomeações na mesma pasta e as sobras
    /// (versão antiga, cópia recusada ou incompleta) vão para a Lixeira.
    static let script = #"""
    #!/bin/sh
    PID="$1"; SRC="$2"; DEST="$3"; TRASH="$4"; REQ="$5"; LOG="$6"; REOPEN="$7"; WORK="$8"; VERSION="$9"
    DIR="$(dirname "$DEST")"
    STAGE=""; BACKUP=""; MOVED=""
    umask 022

    # Como administrador, só escreve num registro que já existe e não é um link (ele fica na pasta do usuário).
    if [ "$(id -u)" = 0 ] && { [ -L "$LOG" ] || [ ! -f "$LOG" ]; }; then LOG=/dev/null; fi

    log() { echo "$(date '+%Y-%m-%dT%H:%M:%S%z') [instalador] $*" >> "$LOG" 2>/dev/null; }

    # Move $1 para a Lixeira com o nome "$2 <data>.app" (sem sobrescrever nada); o destino fica em MOVED.
    to_trash() {
        /bin/mkdir -p "$TRASH" || return 1
        base="$TRASH/$2 $(date '+%Y-%m-%d %H.%M.%S')"
        MOVED="$base.app"; n=1
        while [ -e "$MOVED" ] || [ -L "$MOVED" ]; do MOVED="$base $n.app"; n=$((n + 1)); done
        /bin/mv "$1" "$MOVED"
    }

    reopen() {
        [ -e "$DEST" ] || return 0
        case "$REOPEN" in
            none) ;;
            user) /usr/bin/open "$DEST" ;;
            *[!0-9]*|'') ;;
            *) if [ "$(id -u)" = 0 ]; then
                   /bin/launchctl asuser "$REOPEN" /usr/bin/sudo -u "#$REOPEN" /usr/bin/open "$DEST"
               else
                   /usr/bin/open "$DEST"
               fi ;;
        esac
    }

    cleanup() {
        if [ -n "$STAGE" ] && { [ -e "$STAGE" ] || [ -L "$STAGE" ]; }; then
            if to_trash "$STAGE" "FileDiet (atualização não instalada)"; then
                log "cópia não usada movida para $MOVED"
            else
                log "AVISO: não foi possível mover $STAGE para a Lixeira"
            fi
        fi
        case "$WORK" in
            */FileDiet-Updater-*) [ -d "$WORK" ] && [ ! -L "$WORK" ] && /bin/rm -rf "$WORK" ;;
        esac
    }

    fail() {
        log "ERRO: $*"
        if [ -n "$BACKUP" ] && [ -e "$BACKUP" ]; then
            # Tira do lugar o que estiver no destino (a versão nova recusada) e devolve a antiga.
            if [ -e "$DEST" ] || [ -L "$DEST" ]; then
                if to_trash "$DEST" "FileDiet (versão recusada)"; then log "versão recusada movida para $MOVED"; fi
            fi
            if [ ! -e "$DEST" ] && [ ! -L "$DEST" ] && /bin/mv "$BACKUP" "$DEST"; then
                log "versão anterior devolvida para $DEST"
            else
                log "ERRO: a versão anterior ficou em $BACKUP"
            fi
        fi
        cleanup
        reopen
        exit 1
    }

    log "início: $SRC -> $DEST (versão $VERSION)"

    # 1. Espera o FileDiet fechar (até 20 s).
    i=0
    while /bin/kill -0 "$PID" 2>/dev/null; do
        i=$((i + 1))
        if [ "$i" -ge 100 ]; then log "ERRO: o FileDiet (PID $PID) não fechou em 20 s; nada foi alterado"; exit 1; fi
        /bin/sleep 0.2
    done

    # 2. Copia a versão nova para a pasta de destino e confere assinatura e versão da cópia.
    [ -d "$SRC" ] && [ ! -L "$SRC" ] || fail "app novo não encontrado em $SRC"
    [ -n "$VERSION" ] || fail "versão esperada não informada"
    TRY="$DIR/.FileDiet-atualizacao-$$.app"
    { [ -e "$TRY" ] || [ -L "$TRY" ]; } && fail "pasta de preparação já existe: $TRY"
    STAGE="$TRY"
    /usr/bin/ditto "$SRC" "$STAGE" || fail "não foi possível copiar a versão nova"
    /usr/bin/xattr -dr com.apple.quarantine "$STAGE" 2>/dev/null
    /usr/bin/codesign --verify --deep --strict -R "=$REQ" "$STAGE" >> "$LOG" 2>&1 \
        || fail "a cópia da versão nova não passou na verificação de assinatura"
    GOT="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$STAGE/Contents/Info.plist" 2>/dev/null)"
    [ "$GOT" = "$VERSION" ] || fail "a cópia traz a versão '$GOT', mas a esperada é '$VERSION'"

    # 3. Troca por renomeação na mesma pasta: antiga -> reserva, nova -> destino.
    if [ -e "$DEST" ] || [ -L "$DEST" ]; then
        TRY="$DIR/.FileDiet-anterior-$$.app"
        { [ -e "$TRY" ] || [ -L "$TRY" ]; } && fail "pasta de reserva já existe: $TRY"
        /bin/mv "$DEST" "$TRY" || fail "não foi possível tirar a versão antiga do lugar"
        BACKUP="$TRY"
    fi
    /bin/mv "$STAGE" "$DEST" || fail "não foi possível colocar a versão nova em $DEST"
    STAGE=""
    /usr/bin/codesign --verify --deep --strict -R "=$REQ" "$DEST" >> "$LOG" 2>&1 \
        || fail "a versão nova não passou na verificação final"

    # 4. Versão antiga para a Lixeira (nunca apagada).
    if [ -n "$BACKUP" ]; then
        if to_trash "$BACKUP" "FileDiet"; then
            log "versão antiga movida para $MOVED"
        else
            log "AVISO: não foi possível mover a versão antiga para a Lixeira; ela ficou em $BACKUP"
        fi
        BACKUP=""
    fi

    log "instalada em $DEST"
    cleanup
    reopen
    exit 0
    """#

    static func arguments(plan: Plan, newApp: UpdaterVerifier.Verified, requirement: String, workDir: URL,
                          reopen: String) -> [String] {
        let trash = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash").path
        return [String(ProcessInfo.processInfo.processIdentifier), newApp.path, plan.target, trash, newApp.requirement,
                UpdaterLog.url.path, reopen, workDir.path, newApp.shortVersion]
    }

    /// Comando de shell que roda o script desanexado do app. O script vai no próprio comando (não é lido
    /// de um arquivo numa pasta do usuário) e cada argumento vai entre aspas simples.
    static func command(arguments: [String]) -> String {
        "/usr/bin/nohup /bin/sh -c " + AdminRunner.quote(script) + " filediet-instalador "
            + arguments.map(AdminRunner.quote).joined(separator: " ") + " >/dev/null 2>&1 &"
    }

    /// Inicia o script como o próprio usuário. Volta logo.
    static func launch(arguments: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", command(arguments: arguments)]
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else {
            throw UpdaterError.message("Não foi possível iniciar o instalador (código \(p.terminationStatus)).")
        }
    }

    /// Inicia o mesmo script como administrador (pede a senha). Bloqueia até o pedido terminar:
    /// chame fora da main actor.
    static func launchAsAdmin(arguments: [String], version: UpdaterVersion) -> AdminRunner.Result {
        AdminRunner.run(command(arguments: arguments),
                        prompt: "O FileDiet precisa da senha de administrador para instalar a versão \(version).")
    }
}
