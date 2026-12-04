// =============================================================================================================================
// (9.62) Contents/MacOS/instalar de "Instalar CineSlide.app" (la app del DMG): la ventana del instalador, NATIVA (AppKit +
// SwiftUI), para que se vea AL INSTANTE al hacer doble clic (pedido del usuario: "todo debe ser inmediato, sin tiempo de espera";
// antes la ventana era de Python y salía después de sacar Python y PySide6, unos segundos sin nada en pantalla).
// - Si CineSlide ya está instalado con la misma versión o una más nueva (VERSION_MOTOR de su CineSlide.py), solo lo abre.
// - Si no: muestra la ventana (9.91: diseño «Cinema Productions presenta», igual que en Windows: bandas negras, la foto apagada,
//   el nombre con letras espaciadas y una tira de película con un fotograma por paso), ejecuta Resources/instalar_mac.sh (CINESLIDE_VENTANA=1) y sigue el avance que escribe en CINESLIDE_AVANCE (una línea
//   por evento: PASO / OK / AVISO / DETALLE / FALLO / FIN, tabulador, texto). Al terminar abre CineSlide (la app de app.txt) de
//   inmediato, se cierra y expulsa el DMG. Si falla: el motivo, "Ver registro" y "Cerrar".
//   instalar --demo | --demo-error      simula una instalación (para ver el diseño: probar-instalador.yml saca capturas)
// Lo compila construir-dmg.yml en una Mac de GitHub (swiftc, arm64 + x86_64 con lipo); Windows no puede.
// =============================================================================================================================
import AppKit
import SwiftUI

// ---------------------------------------------------------------------------------------------------------------- colores
extension Color {
    init(hex: UInt32, a: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xff) / 255, green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255, opacity: a)
    }
}

let ROSA = Color(hex: 0xff4fa8), VIOLETA = Color(hex: 0x9b6cff), CIAN = Color(hex: 0x2fd3f0)
let TEXTO = Color(hex: 0xf4eff9), SUAVE = Color(hex: 0xb4aac6), TENUE = Color(hex: 0x6c6382)
let VERDE = Color(hex: 0x3ed392), ROJO = Color(hex: 0xff6b6b), AMBAR = Color(hex: 0xffc46b)
let PASOS = ["Carpetas de CineSlide", "Python y la interfaz", "Programa CineSlide", "Motor de video (ffmpeg)", "Configuración",
             "App en Aplicaciones y en el Dock", "Plantillas de video"]
// (9.91) el dorado de «CINEMA PRODUCTIONS PRESENTA» y dónde terminan la banda de arriba y empieza la de abajo
let ORO = Color(hex: 0xe3a949)
let ARRIBA: CGFloat = 58, ABAJO: CGFloat = 484
// porcentaje al empezar y al terminar cada paso (0 = sacar el paquete) y segundos típicos: dentro de un paso la barra avanza sola
// hacia su final sin llegar, así nunca se ve detenida
let TRAMOS: [(Double, Double)] = [(0, 3), (3, 5), (5, 45), (45, 58), (58, 80), (80, 84), (84, 95), (95, 99)]
let DURACION: [Double] = [2, 1, 10, 4, 6, 1, 4, 2]

let HOME = NSHomeDirectory()
let DIR = HOME + "/Library/Application Support/CineSlide"

func quitarANSI(_ s: String) -> String {
    let rx = try! NSRegularExpression(pattern: "\u{1B}\\[[0-9;?]*[A-Za-z]")
    return rx.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "")
}

func numeroVersion(_ v: String) -> Int {
    let p = v.split(separator: ".").map { Int($0) ?? 0 }
    return (p.count > 0 ? p[0] : 0) * 1_000_000 + (p.count > 1 ? p[1] : 0) * 1_000 + (p.count > 2 ? p[2] : 0)
}

func versionInstalada() -> String? {
    guard let texto = try? String(contentsOfFile: DIR + "/CineSlide.py", encoding: .utf8) else { return nil }
    let rx = try! NSRegularExpression(pattern: "^VERSION_MOTOR = \"([0-9.]+)\"", options: [.anchorsMatchLines])
    guard let m = rx.firstMatch(in: texto, range: NSRange(texto.startIndex..., in: texto)),
          let r = Range(m.range(at: 1), in: texto) else { return nil }
    return String(texto[r])
}

func appInstalada() -> String? {
    if let s = try? String(contentsOfFile: DIR + "/app.txt", encoding: .utf8) {
        let ruta = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if !ruta.isEmpty && FileManager.default.fileExists(atPath: ruta) { return ruta }
    }
    for ruta in ["/Applications/CineSlide.app", HOME + "/Applications/CineSlide.app"] where FileManager.default.fileExists(atPath: ruta) {
        return ruta
    }
    return nil
}

// ---------------------------------------------------------------------------------------------------------------- avance
final class Avance: ObservableObject {
    @Published var paso = 0
    @Published var detalles = Array(repeating: [String](), count: 8)
    @Published var avisos = Array(repeating: "", count: 8)
    @Published var vivo = ""
    @Published var estado = "instalando"           // instalando | listo | error
    @Published var mensaje = ""
    @Published var valor: Double = 0
    var tPaso = Date()
    var tEstado = Date()
    private let rxPaso = try! NSRegularExpression(pattern: "([0-9])\\s*/\\s*7")

    func evento(_ bruto: String) {
        guard estado == "instalando" else { return }
        let limpio = quitarANSI(bruto).trimmingCharacters(in: CharacterSet(charactersIn: "\r\n"))
        let partes = limpio.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
        let tipo = partes.first.map { String($0) } ?? ""
        let texto = partes.count > 1 ? String(partes[1]).trimmingCharacters(in: .whitespaces) : ""
        switch tipo {
        case "PASO":
            var n = 0
            if let m = rxPaso.firstMatch(in: texto, range: NSRange(texto.startIndex..., in: texto)),
               let r = Range(m.range(at: 1), in: texto) { n = Int(texto[r]) ?? 0 }
            if n > paso { paso = n; tPaso = Date(); vivo = "" }
        case "OK":
            if !texto.isEmpty { detalles[paso].append(texto.replacingOccurrences(of: HOME, with: "~")) }
        case "AVISO":
            if !texto.isEmpty { avisos[paso] = texto }
        case "DETALLE":
            if !texto.isEmpty { vivo = texto }
        case "FALLO":
            estado = "error"; mensaje = texto.isEmpty ? "Algo salió mal." : texto; tEstado = Date()
        case "FIN":
            estado = "listo"; tEstado = Date()
        default:
            break
        }
    }

    func objetivo() -> Double {
        if estado == "listo" { return 100 }
        let i = min(max(paso, 0), 7)
        let (a, b) = TRAMOS[i]
        let k = Date().timeIntervalSince(tPaso)
        return a + (b - a) * min(1, 0.9 * (1 - exp(-k / DURACION[i])))
    }

    func avanzar(_ dt: Double) {
        let obj = objetivo()
        valor += (obj - valor) * min(1, dt * (estado == "listo" ? 5 : 2.4))
    }
}

// ---------------------------------------------------------------------------------------------------------------- vista
// (9.91) Diseño «Cinema Productions presenta» (el mismo que la ventana de Windows; pedido: "más elegante y no tan IA"): bandas negras
// arriba y abajo, la foto real (paquete/vistas/fondo.jpg) apagada al centro, el nombre con letras finas y espaciadas, una tira de
// película con un fotograma por paso (paquete/vistas/tira_N.jpg: en color los hechos, en gris los que faltan, con marco blanco el que
// corre), una línea fina de avance y un botón de contorno. Sin degradados neón ni brillos: blanco, grises y un dorado.
struct BotonContorno: ButtonStyle {
    var rojo = false
    func makeBody(configuration: Configuration) -> some View {
        Contorno(etiqueta: configuration.label, rojo: rojo, pulsado: configuration.isPressed)
    }
    struct Contorno<L: View>: View {
        let etiqueta: L
        let rojo: Bool
        let pulsado: Bool
        @Environment(\.isEnabled) var activo
        @State var sobre = false
        var body: some View {
            let linea = rojo ? ROJO : Color.white
            etiqueta
                .font(.system(size: 12, weight: .bold)).tracking(3)
                .foregroundColor(sobre && activo ? (rojo ? .white : Color(hex: 0x0c0c0e)) : linea.opacity(activo ? 1 : 0.8))
                .frame(width: 226, height: 46)
                .background(Capsule().fill(sobre && activo ? linea.opacity(0.95) : Color.clear))
                .overlay(Capsule().stroke(linea.opacity(activo ? 0.85 : 0.5), lineWidth: 1.2))
                .opacity(pulsado ? 0.8 : 1)
                .onHover { sobre = $0 }
        }
    }
}

struct VistaInstalador: View {
    @ObservedObject var av: Avance
    let version: String
    let mac: String
    let icono: NSImage?
    let foto: NSImage?
    let tira: [NSImage]
    let verRegistro: () -> Void
    let minimizar: () -> Void
    let cerrar: () -> Void

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            ZStack(alignment: .topLeading) {
                fondo
                bandaArriba.frame(width: 900, height: ARRIBA)
                centro(t).frame(width: 900).padding(.top, 96)
                bandaAbajo.frame(width: 900, height: 560 - ABAJO).offset(y: ABAJO)
            }
            .frame(width: 900, height: 560)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
        }
    }

    // ---- la foto apagada entre las dos bandas negras
    var fondo: some View {
        ZStack(alignment: .topLeading) {
            Color(hex: 0x0c0c0e)
            ZStack {
                if let foto = foto {
                    Image(nsImage: foto).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                        .frame(width: 900, height: ABAJO - ARRIBA).clipped()
                }
                LinearGradient(stops: [Gradient.Stop(color: .black.opacity(0.69), location: 0), Gradient.Stop(color: .black.opacity(0.49), location: 0.42),
                                       Gradient.Stop(color: .black.opacity(0.59), location: 0.7), Gradient.Stop(color: .black.opacity(0.86), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .frame(width: 900, height: ABAJO - ARRIBA).offset(y: ARRIBA)
            Color(hex: 0x050506).frame(width: 900, height: ARRIBA)
            Color(hex: 0x050506).frame(width: 900, height: 560 - ABAJO).offset(y: ABAJO)
            Rectangle().fill(Color.white.opacity(0.1)).frame(width: 900, height: 1).offset(y: ARRIBA)
            Rectangle().fill(Color.white.opacity(0.1)).frame(width: 900, height: 1).offset(y: ABAJO - 1)
        }
        .frame(width: 900, height: 560, alignment: .topLeading)
    }

    var bandaArriba: some View {
        HStack(spacing: 12) {
            if let icono = icono {
                Image(nsImage: icono).resizable().interpolation(.high).frame(width: 30, height: 30)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            Text("Instalar CineSlide").font(.system(size: 14, weight: .semibold)).foregroundColor(TEXTO)
            Spacer()
            BotonRedondo(cerrar: false, accion: minimizar)
            BotonRedondo(cerrar: true, accion: cerrar).disabled(av.estado == "instalando")
        }
        .padding(.horizontal, 26)
    }

    // ---- presentación, tira, estado y línea de avance
    var linea: String {
        if av.estado == "listo" { return "CineSlide está listo" }
        if av.estado == "error" { return "No se pudo instalar · se detuvo en: \(PASOS[max(0, av.paso - 1)])" }
        if av.paso == 0 { return "Preparando el instalador" }
        return PASOS[av.paso - 1]                               // (9.97) solo el paso: la tira ya dice cuánto falta
    }

    func centro(_ t: Double) -> some View {
        VStack(spacing: 0) {
            Text("CINEMA PRODUCTIONS").font(.system(size: 10.5, weight: .bold)).tracking(5.5).foregroundColor(ORO)
            Text("CINESLIDE").font(.system(size: 42, weight: .ultraLight)).tracking(15).foregroundColor(TEXTO).padding(.top, 10)
                .padding(.leading, 15)
            Text(version).font(.system(size: 10.5)).tracking(4).foregroundColor(Color(hex: 0xc4c4ca)).padding(.top, 10)
            peliculas(t).padding(.top, 30)
            HStack(alignment: .firstTextBaseline) {
                Text(linea).font(.system(size: 15)).foregroundColor(TEXTO).lineLimit(1)
                Spacer(minLength: 20)
                Text("\(Int(av.valor.rounded())) %").font(.system(size: 21, weight: .light)).monospacedDigit().foregroundColor(TEXTO)
            }
            .padding(.top, 30)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.white.opacity(0.2))
                    Rectangle().fill(av.estado == "error" ? ROJO : Color.white).frame(width: g.size.width * CGFloat(min(100, max(0, av.valor))) / 100)
                }
            }
            .frame(height: 2).padding(.top, 12)
        }
        .padding(.horizontal, 41)
    }

    func peliculas(_ t: Double) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: 0x18181a, a: 0.92))
            VStack {
                perforaciones
                Spacer()
                perforaciones
            }
            .padding(.vertical, 9)
            HStack(spacing: 10) {
                ForEach(1...7, id: \.self) { i in fotograma(i, t) }
            }
            .padding(.horizontal, 20)
        }
        .frame(height: 122)
    }

    var perforaciones: some View {
        HStack(spacing: 9) {
            ForEach(0..<41, id: \.self) { _ in RoundedRectangle(cornerRadius: 2).fill(Color(hex: 0x040405)).frame(width: 10, height: 7) }
        }
        .frame(maxWidth: .infinity).clipped()
    }

    func fotograma(_ i: Int, _ t: Double) -> some View {
        let hecho = av.estado == "listo" || i < av.paso
        let actual = av.estado != "listo" && i == av.paso
        let mal = actual && av.estado == "error"
        let aviso = !av.avisos[i].isEmpty
        let enColor = hecho || actual
        let borde: Color = mal ? ROJO : (aviso ? AMBAR : (actual ? Color.white.opacity(0.7 + 0.3 * sin(t * 3.2)) : Color.clear))
        return ZStack {
            if tira.isEmpty {
                Color.white.opacity(enColor ? 0.35 : 0.15)
            } else {
                Image(nsImage: tira[(i - 1) % tira.count]).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                    .grayscale(enColor ? 0 : 1)
                    .overlay(Color.black.opacity(enColor ? 0 : 0.42))
            }
        }
        .frame(width: 96, height: 72).clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(borde, lineWidth: 1.6).padding(-2))
    }

    // ---- banda de abajo: registro, una línea al centro y el botón
    var nota: (String, Color) {
        if av.estado == "error" { return (av.mensaje, ROJO) }
        if av.estado == "listo" { return ("Abriendo CineSlide…", TEXTO.opacity(0.75)) }
        return ("", TEXTO.opacity(0.6))
    }

    var bandaAbajo: some View {
        HStack(spacing: 18) {
            Button(action: verRegistro) {
                Text("Ver detalles").font(.system(size: 13)).underline().foregroundColor(TEXTO.opacity(0.85))
            }
            .buttonStyle(.plain).frame(width: 150, alignment: .leading)
            Text(nota.0).font(.system(size: 12)).foregroundColor(nota.1).lineLimit(1).truncationMode(.tail)
                .frame(maxWidth: .infinity)
            Button(av.estado == "error" ? "CERRAR" : (av.estado == "listo" ? "ABRIENDO…" : "INSTALANDO…"), action: cerrar)
                .buttonStyle(BotonContorno()).disabled(av.estado != "error")
        }
        .padding(.horizontal, 41)
    }
}

struct BotonRedondo: View {
    let cerrar: Bool
    let accion: () -> Void
    @Environment(\.isEnabled) var activo
    @State var sobre = false
    var body: some View {
        Button(action: accion) {
            ZStack {
                Circle().fill(Color.white.opacity(sobre && activo ? (cerrar ? 0.24 : 0.14) : 0))
                Circle().stroke(Color.white.opacity(sobre && activo ? 0.92 : 0.58), lineWidth: 1.2)
                Image(systemName: cerrar ? "xmark" : "minus").font(.system(size: 11, weight: .regular)).foregroundColor(Color.white.opacity(activo ? 0.9 : 0.45))
            }
            .frame(width: 30, height: 30)
        }
        .buttonStyle(.plain)
        .onHover { sobre = $0 }
    }
}

// ---------------------------------------------------------------------------------------------------------------- app
final class VentanaSinMarco: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class Instalador: NSObject, NSApplicationDelegate {
    let av = Avance()
    var ventana: NSWindow?
    var reloj: Timer?
    var proceso: Process?
    var rutaAvance = ""
    var rutaRegistro = ""
    var pos: UInt64 = 0
    var resto = Data()
    var antes = Date()
    var terminado = false
    var demo: [(Double, String)] = []
    var tDemo = Date()
    let args = CommandLine.arguments
    var esDemo: Bool { args.contains("--demo") || args.contains("--demo-error") }
    lazy var recursos = Bundle.main.resourcePath ?? "."
    lazy var version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "?"

    func applicationDidFinishLaunching(_ n: Notification) {
        // ya instalado (igual o más nuevo): solo se abre CineSlide
        if !esDemo, let inst = versionInstalada(), let app = appInstalada(),
           FileManager.default.isExecutableFile(atPath: DIR + "/python/bin/python3"),
           FileManager.default.fileExists(atPath: DIR + "/datos/config.json"),
           numeroVersion(inst) >= numeroVersion(version) {
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: app), configuration: NSWorkspace.OpenConfiguration()) { _, _ in
                DispatchQueue.main.async { NSApp.terminate(nil) }
            }
            return
        }
        #if arch(arm64)
        let mac = "Mac con Apple Silicon"
        #else
        let mac = "Mac con procesador Intel"
        #endif
        let icono = NSImage(contentsOfFile: recursos + "/paquete/CineSlide.png") ?? NSApp.applicationIconImage
        // (9.91) la foto de la ventana (fondo.jpg; si falta, banner.jpg) y los fotogramas de la tira de película
        let vistas = recursos + "/paquete/vistas/"
        let foto = NSImage(contentsOfFile: vistas + "fondo.jpg") ?? NSImage(contentsOfFile: vistas + "banner.jpg")
        let tira = (1...8).compactMap { NSImage(contentsOfFile: vistas + "tira_\($0).jpg") }
        let vista = VistaInstalador(av: av, version: version, mac: mac, icono: icono, foto: foto, tira: tira,
                                    verRegistro: { [weak self] in self?.verRegistro() },
                                    minimizar: { [weak self] in self?.ventana?.miniaturize(nil) },
                                    cerrar: { NSApp.terminate(nil) })
        let w = VentanaSinMarco(contentRect: NSRect(x: 0, y: 0, width: 900, height: 560), styleMask: [.borderless, .miniaturizable],
                                backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = true
        w.isMovableByWindowBackground = true
        w.title = "Instalar CineSlide"
        w.contentView = NSHostingView(rootView: vista)
        w.center()
        w.makeKeyAndOrderFront(nil)
        ventana = w
        NSApp.activate(ignoringOtherApps: true)
        if esDemo { empezarDemo() } else { empezar() }
        antes = Date()
        reloj = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.tic() }
    }

    func applicationShouldTerminate(_ s: NSApplication) -> NSApplication.TerminateReply {
        (av.estado == "instalando" && !esDemo) ? .terminateCancel : .terminateNow     // no se cierra a media instalación
    }

    // ---- la instalación de verdad: instalar_mac.sh
    func empezar() {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: DIR + "/datos/logs", withIntermediateDirectories: true)
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd_HHmmss"
        rutaRegistro = DIR + "/datos/logs/instalador_mac_\(f.string(from: Date())).log"
        rutaAvance = NSTemporaryDirectory() + "cineslide_avance_\(ProcessInfo.processInfo.processIdentifier).txt"
        fm.createFile(atPath: rutaAvance, contents: Data())
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [recursos + "/instalar_mac.sh"]
        var env = ProcessInfo.processInfo.environment
        env["CINESLIDE_PAQUETE"] = recursos + "/paquete"
        env["CINESLIDE_VENTANA"] = "1"
        env["CINESLIDE_AVANCE"] = rutaAvance
        env["CINESLIDE_LOG"] = rutaRegistro
        p.environment = env
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        p.terminationHandler = { [weak self] proc in
            let st = proc.terminationStatus
            DispatchQueue.main.async { self?.termino(st) }
        }
        do {
            try p.run()
            proceso = p
        } catch {
            av.evento("FALLO\tNo se pudo empezar la instalación: \(error.localizedDescription)")
        }
    }

    func leer() {
        guard !rutaAvance.isEmpty, let fh = FileHandle(forReadingAtPath: rutaAvance) else { return }
        defer { try? fh.close() }
        do { try fh.seek(toOffset: pos) } catch { return }
        let datos = fh.readDataToEndOfFile()
        if datos.isEmpty { return }
        pos += UInt64(datos.count)
        resto.append(datos)
        while let i = resto.firstIndex(of: 0x0A) {
            let linea = Data(resto[resto.startIndex..<i])
            resto = Data(resto[resto.index(after: i)...])
            av.evento(String(decoding: linea, as: UTF8.self))
        }
    }

    func termino(_ st: Int32) {
        leer()
        if av.estado == "instalando" {
            if st == 0 {
                av.evento("FIN\t")
            } else {
                av.evento("FALLO\tEl instalador se detuvo antes de terminar (código \(st)). Ábrelo otra vez; si se repite, envíanos el registro.")
            }
        }
    }

    func tic() {
        let ahora = Date()
        let dt = min(0.1, max(0, ahora.timeIntervalSince(antes)))
        antes = ahora
        if esDemo { alimentarDemo() } else { leer() }
        av.avanzar(dt)
        if av.estado == "listo" && !terminado && !esDemo {
            terminado = true
            abrirCineSlideYSalir()
        }
    }

    // ---- al terminar: CineSlide YA (sin cuenta atrás), el instalador se cierra y el DMG se expulsa
    func abrirCineSlideYSalir() {
        if let app = appInstalada() {
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: app), configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
        }
        let expulsar = Process()
        expulsar.executableURL = URL(fileURLWithPath: "/bin/sh")
        expulsar.arguments = ["-c", "sleep 3; for v in /Volumes/CineSlide*; do [ -d \"$v/Instalar CineSlide.app/Contents/Resources/paquete\" ] && /usr/bin/hdiutil detach \"$v\" -quiet; done; exit 0"]
        expulsar.standardInput = FileHandle.nullDevice
        expulsar.standardOutput = FileHandle.nullDevice
        expulsar.standardError = FileHandle.nullDevice
        try? expulsar.run()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { NSApp.terminate(nil) }
    }

    func verRegistro() {
        guard !rutaRegistro.isEmpty, let texto = try? String(contentsOfFile: rutaRegistro, encoding: .utf8) else { return }
        let limpio = (rutaRegistro as NSString).deletingPathExtension + "_para_leer.txt"
        try? quitarANSI(texto).write(toFile: limpio, atomically: true, encoding: .utf8)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-e", limpio]
        try? p.run()
    }

    // ---- simulación (--demo / --demo-error)
    func empezarDemo() {
        tDemo = Date()
        demo = [(0.0, "PASO\tPreparando el instalador"), (0.3, "OK\tPaquete listo."), (0.5, "PASO\t1/7  Carpetas"),
                (0.7, "OK\t\(DIR)"), (0.9, "PASO\t2/7  Python y PySide6 (interfaz)"), (4.5, "OK\tPython 3.15.2"),
                (4.7, "OK\tPySide6 / Qt 6.12.1"), (4.9, "PASO\t3/7  Programa CineSlide"),
                (5.8, "OK\tCineSlide \(version) con las vistas previas de los temas"), (6.0, "OK\tPrograma precompilado (abre más rápido)"),
                (6.2, "PASO\t4/7  ffmpeg (motor Express)"), (7.6, "OK\tffmpeg 9.1"),
                (7.9, "OK\tVideo por hardware de Apple (VideoToolbox): sí")]
        if args.contains("--demo-error") {
            demo.append((8.4, "FALLO\tNo se pudo escribir la configuración."))
        } else {
            demo += [(8.2, "PASO\t5/7  Configuración"), (8.5, "OK\tdatos/config.json"), (8.7, "PASO\t6/7  App CineSlide (Aplicaciones)"),
                     (9.6, "OK\t/Applications/CineSlide.app (también en Launchpad y Spotlight)"), (9.8, "OK\tFijado en el Dock"),
                     (10.0, "PASO\t7/7  Plantillas de video"), (10.3, "OK\tSe preparan solas en segundo plano"), (10.6, "FIN\t\(version)")]
        }
    }

    func alimentarDemo() {
        let k = Date().timeIntervalSince(tDemo)
        while let e = demo.first, e.0 <= k {
            demo.removeFirst()
            av.evento(e.1)
        }
    }
}

@main
struct Principal {
    static func main() {
        let app = NSApplication.shared
        let delegado = Instalador()
        app.delegate = delegado
        app.setActivationPolicy(.regular)
        app.run()
    }
}
