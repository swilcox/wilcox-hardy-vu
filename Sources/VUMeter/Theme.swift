import SwiftUI

/// Everything that gives a meter its look. Add a new theme by adding a static
/// instance and appending it to `all`.
struct VUTheme: Identifiable, Hashable {
    var id: String { name }

    let name: String
    let brand: String
    let model: String

    // Dial face
    let faceCenter: Color
    let faceEdge: Color
    let ink: Color          // ticks, numerals, lettering
    let redZone: Color
    let percentScale: Color

    // Needle
    let needle: Color
    let needleHub: Color

    // Bezel & cabinet
    let bezelLight: Color
    let bezelDark: Color
    let cabinetTop: Color
    let cabinetBottom: Color
    let plateText: Color

    // Lighting
    let backlight: Color
    let backlightOpacity: Double
    let lampOff: Color
    let lampOn: Color

    // Type
    let scriptFont: String
    let scaleFont: String

    static let retro = VUTheme(
        name: "Wilcox-Hardy '58",
        brand: "Wilcox-Hardy",
        model: "MODEL 214-A",
        faceCenter: Color(red: 0.949, green: 0.918, blue: 0.827),
        faceEdge: Color(red: 0.871, green: 0.827, blue: 0.702),
        ink: Color(red: 0.165, green: 0.141, blue: 0.110),
        redZone: Color(red: 0.710, green: 0.153, blue: 0.114),
        percentScale: Color(red: 0.416, green: 0.365, blue: 0.290),
        needle: Color(red: 0.110, green: 0.090, blue: 0.071),
        needleHub: Color(red: 0.153, green: 0.129, blue: 0.102),
        bezelLight: Color(red: 0.290, green: 0.235, blue: 0.184),
        bezelDark: Color(red: 0.078, green: 0.063, blue: 0.047),
        cabinetTop: Color(red: 0.216, green: 0.153, blue: 0.110),
        cabinetBottom: Color(red: 0.110, green: 0.075, blue: 0.051),
        plateText: Color(red: 0.878, green: 0.812, blue: 0.663),
        backlight: Color(red: 1.0, green: 0.875, blue: 0.627),
        backlightOpacity: 0.22,
        lampOff: Color(red: 0.286, green: 0.075, blue: 0.055),
        lampOn: Color(red: 1.0, green: 0.231, blue: 0.137),
        scriptFont: "SnellRoundhand-Bold",
        scaleFont: "AvenirNextCondensed-Medium"
    )

    static let midnight = VUTheme(
        name: "Midnight Broadcast",
        brand: "Wilcox-Hardy",
        model: "MODEL 214-N",
        faceCenter: Color(red: 0.102, green: 0.090, blue: 0.071),
        faceEdge: Color(red: 0.051, green: 0.043, blue: 0.031),
        ink: Color(red: 0.937, green: 0.871, blue: 0.702),
        redZone: Color(red: 1.0, green: 0.357, blue: 0.251),
        percentScale: Color(red: 0.702, green: 0.616, blue: 0.443),
        needle: Color(red: 0.980, green: 0.902, blue: 0.729),
        needleHub: Color(red: 0.784, green: 0.702, blue: 0.537),
        bezelLight: Color(red: 0.263, green: 0.263, blue: 0.275),
        bezelDark: Color(red: 0.043, green: 0.043, blue: 0.051),
        cabinetTop: Color(red: 0.098, green: 0.098, blue: 0.110),
        cabinetBottom: Color(red: 0.035, green: 0.035, blue: 0.043),
        plateText: Color(red: 0.749, green: 0.702, blue: 0.580),
        backlight: Color(red: 1.0, green: 0.671, blue: 0.302),
        backlightOpacity: 0.16,
        lampOff: Color(red: 0.286, green: 0.075, blue: 0.055),
        lampOn: Color(red: 1.0, green: 0.298, blue: 0.157),
        scriptFont: "SnellRoundhand-Bold",
        scaleFont: "AvenirNextCondensed-Medium"
    )

    static let all: [VUTheme] = [.retro, .midnight]

    static func named(_ name: String) -> VUTheme {
        all.first { $0.name == name } ?? .retro
    }
}
