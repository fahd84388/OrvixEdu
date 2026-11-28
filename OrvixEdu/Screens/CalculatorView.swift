import SwiftUI

struct CalculatorView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @StateObject private var calc = CalculatorEngine()

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(hex: "#0f172a").ignoresSafeArea()

                VStack(spacing: 10) {
                    // CASIO Two-Line ClassWiz LCD
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            HStack(spacing: 6) {
                                if calc.isShift {
                                    Text("S")
                                        .font(.caption2.weight(.black))
                                        .padding(.horizontal, 4)
                                        .background(Color(hex: "#0f1b0e"))
                                        .foregroundStyle(Color(hex: "#c5d3b0"))
                                        .clipShape(RoundedRectangle(cornerRadius: 3))
                                }
                                Text(calc.isDeg ? "DEG" : "RAD")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 4)
                                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(hex: "#0f1b0e")))
                                if calc.memory != 0 {
                                    Text("M")
                                        .font(.caption2.weight(.black))
                                        .padding(.horizontal, 4)
                                        .background(Color(hex: "#0f1b0e"))
                                        .foregroundStyle(Color(hex: "#c5d3b0"))
                                        .clipShape(RoundedRectangle(cornerRadius: 3))
                                }
                            }
                            Spacer()
                            Text("CLASSWIZ").font(.caption2.weight(.bold))
                        }

                        Text(calc.expression.isEmpty ? "0" : calc.expression)
                            .font(.system(.body, design: .monospaced).weight(.bold))
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Text(calc.resultText)
                            .font(.system(size: 28, weight: .black, design: .monospaced))
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .foregroundStyle(Color(hex: "#0f1b0e"))
                    .padding(12)
                    .background(Color(hex: "#c5d3b0"))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "#334155"), lineWidth: 3))

                    // Control Row (5 cols)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                        ctrlBtn("SHIFT", color: .yellow) { calc.toggleShift() }
                        ctrlBtn("DEG/RAD", color: .cyan) { calc.toggleDeg() }
                        ctrlBtn("(", color: .white) { calc.press("(") }
                        ctrlBtn(")", color: .white) { calc.press(")") }
                        ctrlBtn("S⇔D", color: .mint) { calc.toggleSD() }
                    }

                    // Scientific Row (6 cols)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                        sciBtn("x⁻¹", "x!") { calc.pressSci("inv") }
                        sciBtn("√□", "∛□") { calc.pressSci("sqrt") }
                        sciBtn("x²", "x³") { calc.pressSci("sq") }
                        sciBtn("xⁿ", "ⁿ√") { calc.pressSci("pow") }
                        sciBtn("log", "10ˣ") { calc.pressSci("log") }
                        sciBtn("ln", "eˣ") { calc.pressSci("ln") }

                        sciBtn("(-)", "%") { calc.press("-") }
                        sciBtn("sin", "sin⁻¹") { calc.pressSci("sin") }
                        sciBtn("cos", "cos⁻¹") { calc.pressSci("cos") }
                        sciBtn("tan", "tan⁻¹") { calc.pressSci("tan") }
                        sciBtn("π", "e") { calc.pressSci("pi") }
                        sciBtn("M+", "MR") { calc.memPlus() }
                    }

                    // Main Keypad (5 cols)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 5), spacing: 7) {
                        numBtn("7") { calc.press("7") }
                        numBtn("8") { calc.press("8") }
                        numBtn("9") { calc.press("9") }
                        fnBtn("DEL", bg: .orange) { calc.backspace() }
                        fnBtn("AC", bg: .orange) { calc.clear() }

                        numBtn("4") { calc.press("4") }
                        numBtn("5") { calc.press("5") }
                        numBtn("6") { calc.press("6") }
                        opBtn("×") { calc.press("×") }
                        opBtn("÷") { calc.press("÷") }

                        numBtn("1") { calc.press("1") }
                        numBtn("2") { calc.press("2") }
                        numBtn("3") { calc.press("3") }
                        opBtn("+") { calc.press("+") }
                        opBtn("−") { calc.press("-") }

                        numBtn("0") { calc.press("0") }
                        numBtn(".") { calc.press(".") }
                        numBtn("×10ˣ") { calc.press("×10^") }
                        numBtn("Ans") { calc.press("Ans") }
                        fnBtn("=", bg: Color(hex: "#2563eb")) { calc.calculate() }
                    }

                    Spacer()
                }
                .padding(12)
                .environment(\.layoutDirection, .leftToRight)
            }
            .navigationTitle("CASIO fx-991EX")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(appState.t("close")) { dismiss() } }
            }
        }
    }

    private func ctrlBtn(_ title: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.heavy))
                .foregroundStyle(color)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color(hex: "#1e293b"))
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private func sciBtn(_ primary: String, _ shift: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Text(shift).font(.system(size: 8)).foregroundStyle(.yellow)
                Text(primary).font(.caption2.weight(.bold)).foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(Color(hex: "#1e293b"))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private func numBtn(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Color(hex: "#334155"))
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    private func opBtn(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Color(hex: "#1e293b"))
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    private func fnBtn(_ title: String, bg: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(bg)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }
}
