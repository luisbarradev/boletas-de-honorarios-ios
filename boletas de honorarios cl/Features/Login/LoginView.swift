import SwiftUI

struct LoginView: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var rutInput = ""
    @State private var password = ""
    @State private var rememberCredentials = true
    @State private var enableBiometrics = true
    @FocusState private var focusedField: Field?

    private enum Field { case rut, password }

    private var isRUTValid: Bool {
        (try? RUT(rutInput)) != nil
    }

    private var canSubmit: Bool {
        isRUTValid && !password.isEmpty && !session.isAuthenticating
    }

    var body: some View {
        Group {
            if horizontalSizeClass == .regular {
                // iPhone Duo unfolded / book / tabletop / iPad:
                // Continuous grouped background so no white stripe appears in the hinge divider.
                ArrangementView {
                    duoHeroPane
                } secondary: {
                    duoFormPane
                }
                .arrangementViewStyle(.split)
                .background(Color(.systemGroupedBackground).ignoresSafeArea())
            } else {
                // iPhone Duo folded cover display / standard iPhone:
                // Tight, scannable layout so everything fits cleanly above the home indicator.
                Form {
                    compactHeroSection
                    credentialsSection
                    securitySection
                    submitSection
                    recoverySection
                }
                .listSectionSpacing(.compact)
                .contentMargins(.top, 8, for: .scrollContent)
                .contentMargins(.bottom, 20, for: .scrollContent)
            }
        }
    }

    // MARK: - iPhone Duo Primary Pane (Brand & Privacy)

    private var duoHeroPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 14) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(.tint)
                        .frame(width: 76, height: 76)
                        .background(.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .accessibilityHidden(true)

                    Text("Boletas de Honorarios")
                        .font(.largeTitle.bold())
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Gestiona tus boletas electrónicas del SII desde un solo lugar, de forma rápida y privada.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 18) {
                    featureRow(
                        icon: "chart.bar.xaxis",
                        tint: .blue,
                        title: "Resumen anual y mensual",
                        subtitle: "KPIs, retenciones y gráficos interactivos con caché offline."
                    )
                    featureRow(
                        icon: "doc.badge.plus",
                        tint: .green,
                        title: "Emite, descarga PDF y anula",
                        subtitle: "Flujo en dos pasos con vista previa oficial del SII."
                    )
                    featureRow(
                        icon: "lock.shield.fill",
                        tint: .orange,
                        title: "Privacidad primero",
                        subtitle: "Conexión directa a sii.cl sin servidores intermedios. Credenciales cifradas en tu Llavero."
                    )
                }
            }
            .frame(maxWidth: 420, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.horizontal, 28)
            .padding(.vertical, 32)
            .containerRelativeFrame(.vertical, alignment: .center)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color(.systemGroupedBackground))
    }

    // MARK: - iPhone Duo Secondary Pane (Form)

    private var duoFormPane: some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("CREDENCIALES SII")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 16)

                    VStack(spacing: 0) {
                        rutFieldRow
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)
                        Divider().padding(.leading, 16)
                        passwordFieldRow
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)
                    }
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    credentialsFooter
                        .font(.footnote)
                        .padding(.horizontal, 16)
                }

                VStack(spacing: 0) {
                    Toggle("Recordar en este dispositivo", isOn: $rememberCredentials)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                    if rememberCredentials {
                        Divider().padding(.leading, 16)
                        Toggle("Bloquear con \(BiometricGate.biometryName)", isOn: $enableBiometrics)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                    }
                }
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                submitButton
                    .padding(.top, 4)

                Link(destination: SIIEndpoints.recoverPasswordURL) {
                    HStack {
                        Text("¿Olvidaste tu Clave Tributaria?")
                        Spacer()
                        Image(systemName: "arrow.up.right.square")
                            .foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .frame(maxWidth: 420)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.horizontal, 24)
            .padding(.vertical, 32)
            .containerRelativeFrame(.vertical, alignment: .center)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color(.systemGroupedBackground))
    }

    private func featureRow(icon: String, tint: Color, title: String, subtitle: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Compact Hero (Cover Display / Standard iPhone)

    private var compactHeroSection: some View {
        Section {
            VStack(spacing: 8) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 56, height: 56)
                    .background(.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .accessibilityHidden(true)

                Text("Boletas de Honorarios")
                    .font(.title3.bold())

                Text("Consulta, resume, descarga y emite tus boletas del SII.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        }
    }

    // MARK: - Shared Form Pieces

    private var rutFieldRow: some View {
        HStack {
            TextField("RUT (ej. 12.345.678-9)", text: $rutInput)
                .keyboardType(.asciiCapable)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .textContentType(.username)
                .focused($focusedField, equals: .rut)
                .submitLabel(.next)
                .onSubmit { focusedField = .password }
                .onChange(of: rutInput) { _, newValue in
                    let formatted = RUT.formatInput(newValue)
                    if formatted != newValue {
                        rutInput = formatted
                    }
                }

            if !rutInput.isEmpty {
                Image(systemName: isRUTValid ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(isRUTValid ? .green : .orange)
                    .accessibilityLabel(isRUTValid ? "RUT válido" : "RUT inválido")
            }
        }
    }

    private var passwordFieldRow: some View {
        SecureField("Clave Tributaria SII", text: $password)
            .textContentType(.password)
            .focused($focusedField, equals: .password)
            .submitLabel(.go)
            .onSubmit {
                if canSubmit { submit() }
            }
    }

    @ViewBuilder
    private var credentialsFooter: some View {
        if let error = session.authError {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
        } else {
            Text("Tus credenciales se envían directamente a sii.cl. Sin servidores intermedios.")
                .foregroundStyle(.secondary)
        }
    }

    private var submitButton: some View {
        Button(action: submit) {
            HStack {
                Spacer()
                if session.isAuthenticating {
                    ProgressView()
                        .padding(.trailing, 6)
                    Text("Conectando con el SII…")
                } else {
                    Text("Iniciar sesión")
                        .fontWeight(.semibold)
                }
                Spacer()
            }
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .disabled(!canSubmit)
    }

    private var credentialsSection: some View {
        Section {
            rutFieldRow
            passwordFieldRow
        } header: {
            Text("Credenciales SII")
        } footer: {
            credentialsFooter
        }
    }

    private var securitySection: some View {
        Section {
            Toggle("Recordar en este dispositivo", isOn: $rememberCredentials)
            if rememberCredentials {
                Toggle("Bloquear con \(BiometricGate.biometryName)", isOn: $enableBiometrics)
            }
        }
    }

    private var submitSection: some View {
        Section {
            submitButton
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
    }

    private var recoverySection: some View {
        Section {
            Link(destination: SIIEndpoints.recoverPasswordURL) {
                HStack {
                    Text("¿Olvidaste tu Clave Tributaria?")
                    Spacer()
                    Image(systemName: "arrow.up.right.square")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func submit() {
        focusedField = nil
        Task {
            await session.signIn(
                rutString: rutInput,
                password: password,
                rememberInKeychain: rememberCredentials,
                enableBiometrics: enableBiometrics
            )
        }
    }
}
