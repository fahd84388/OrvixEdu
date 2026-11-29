import SwiftUI
import PhotosUI
import UIKit

struct AuthOnboardingView: View {
    let canDismiss: Bool
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm = AuthViewModel()
    @State private var selectedPhotoItem: PhotosPickerItem?

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 18) {
                        headerBranding

                        if vm.step == .form {
                            modeSwitcher
                            if vm.mode == .register {
                                registerForm
                            } else {
                                loginForm
                            }
                        } else if vm.step == .otp {
                            otpStepView
                        } else {
                            photoStepView
                        }
                    }
                    .padding(20)
                }
            }
            .toolbar {
                if canDismiss {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title3)
                                .foregroundStyle(theme.textSecondary)
                        }
                    }
                }
            }
            .onAppear {
                vm.prefill(from: appState.user)
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let img = UIImage(data: data) {
                        vm.setPickedImage(img)
                    }
                }
            }
        }
    }

    private var headerBranding: some View {
        VStack(spacing: 8) {
            Image("HeaderLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 64, height: 64)
            Text("ORVIX EDU")
                .font(.title2.weight(.heavy))
                .foregroundStyle(theme.textPrimary)
            Text("Faculty of Engineering - Shoubra, Benha University")
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.accent)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 8)
    }

    private var modeSwitcher: some View {
        Picker("", selection: $vm.mode) {
            Text(appState.language == .arabic ? "إنشاء حساب" : "Register").tag(AuthMode.register)
            Text(appState.language == .arabic ? "تسجيل الدخول" : "Sign In").tag(AuthMode.login)
        }
        .pickerStyle(.segmented)
    }

    private var registerForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Account Type", selection: $vm.accountType) {
                Text(appState.language == .arabic ? "طالب" : "Student").tag(AccountType.student)
                Text(appState.language == .arabic ? "دكتور / معيد" : "Teacher").tag(AccountType.teacher)
            }
            .pickerStyle(.segmented)

            fieldLabel("Full Name (English Letters Only)")
            TextField("e.g. Ahmed Ali", text: $vm.fullName)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .inputStyle(theme: theme)
            if !vm.fullName.isEmpty && !vm.isNameValid {
                Text("Please write your name in English letters only (A-Z).")
                    .font(.caption2)
                    .foregroundStyle(.red)
            }

            fieldLabel("University Email (@feng.bu.edu.eg)")
            TextField("username@feng.bu.edu.eg", text: $vm.email)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .inputStyle(theme: theme)
            if !vm.email.isEmpty && !vm.isRegisterEmailValid {
                Text("Email must end with @feng.bu.edu.eg")
                    .font(.caption2)
                    .foregroundStyle(.red)
            }

            fieldLabel("Phone Number")
            TextField("01012345678", text: $vm.phone)
                .keyboardType(.phonePad)
                .inputStyle(theme: theme)

            fieldLabel("Password")
            SecureField("At least 6 characters", text: $vm.password)
                .inputStyle(theme: theme)

            fieldLabel("Gender")
            Picker("Gender", selection: $vm.gender) {
                Text("Select Gender").tag("")
                Text("Male").tag("male")
                Text("Female").tag("female")
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
            .inputStyle(theme: theme)

            if vm.accountType == .student {
                fieldLabel("Department")
                Picker("Department", selection: $vm.department) {
                    Text("Select Department").tag("")
                    ForEach(AcademicScope.shoubraDepartments, id: \.name) { dep in
                        Text(dep.name).tag(dep.name)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
                .inputStyle(theme: theme)
                .onChange(of: vm.department) { _, _ in
                    vm.program = ""
                    vm.year = ""
                }

                if !vm.isBasicDepartment && !vm.department.isEmpty {
                    fieldLabel("Academic Program")
                    Picker("Program", selection: $vm.program) {
                        Text("Select Program").tag("")
                        ForEach(vm.availablePrograms, id: \.self) { prog in
                            Text(prog).tag(prog)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .inputStyle(theme: theme)

                    fieldLabel("Academic Year")
                    Picker("Year", selection: $vm.year) {
                        Text("Select Academic Year").tag("")
                        ForEach(AcademicScope.years, id: \.value) { y in
                            Text(appState.language == .arabic ? y.labelAr : y.labelEn).tag(y.value)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .inputStyle(theme: theme)
                }
            }

            if let err = vm.errorMessage {
                Text(err).font(.caption.weight(.semibold)).foregroundStyle(.red)
            }

            if appState.isAuthenticated {
                Button {
                    Task { await vm.saveProfileEdits(appState: appState) }
                } label: {
                    primaryButtonLabel(title: "Save Profile Changes", loading: vm.isLoading, color: .green)
                }
                .disabled(vm.isLoading)
            } else {
                Button {
                    Task { await vm.sendVerificationCode() }
                } label: {
                    primaryButtonLabel(title: "Send Verification Code", loading: vm.isLoading, color: theme.accent)
                }
                .disabled(!vm.isRegistrationFormValid || vm.isLoading)
                .opacity(vm.isRegistrationFormValid ? 1 : 0.5)
            }
        }
        .padding(16)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(theme.border))
    }

    private var loginForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            fieldLabel("University Email (@feng.bu.edu.eg)")
            TextField("username@feng.bu.edu.eg", text: $vm.loginEmail)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .inputStyle(theme: theme)

            fieldLabel("Password")
            SecureField("Enter your password", text: $vm.loginPassword)
                .inputStyle(theme: theme)

            if let err = vm.errorMessage {
                Text(err).font(.caption.weight(.semibold)).foregroundStyle(.red)
            }

            Button {
                Task { await vm.signIn(appState: appState) }
            } label: {
                primaryButtonLabel(title: appState.language == .arabic ? "تسجيل الدخول" : "Sign In", loading: vm.isLoading, color: theme.accent)
            }
            .disabled(vm.isLoading)
        }
        .padding(16)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(theme.border))
    }

    private var otpStepView: some View {
        VStack(spacing: 16) {
            Image(systemName: "envelope.badge.shield.half.filled")
                .font(.system(size: 42))
                .foregroundStyle(theme.accent)
            Text("Verify University Email")
                .font(.title3.weight(.bold))
                .foregroundStyle(theme.textPrimary)
            Text("Enter the 6-digit verification code sent to:\n\(vm.email)")
                .font(.caption)
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)

            TextField("000000", text: $vm.otpCode)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .font(.title.monospacedDigit().weight(.bold))
                .inputStyle(theme: theme)

            if let err = vm.errorMessage {
                Text(err).font(.caption.weight(.semibold)).foregroundStyle(.red)
            }

            Button {
                Task { await vm.verifyCode() }
            } label: {
                primaryButtonLabel(title: "Confirm Code", loading: vm.isLoading, color: .green)
            }
            .disabled(vm.isLoading)

            Button("Back to Registration") {
                vm.step = .form
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(theme.textSecondary)
        }
        .padding(18)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var photoStepView: some View {
        VStack(spacing: 16) {
            Text("Profile Photo")
                .font(.title3.weight(.bold))
                .foregroundStyle(theme.textPrimary)
            Text("Add a profile photo or skip to continue with your default avatar.")
                .font(.caption)
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)

            UserAvatarView(photoDataURL: vm.photoBase64DataURL, gender: vm.gender, size: 96)

            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                Text("Choose Photo")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(theme.surfaceElevated)
                    .foregroundStyle(theme.textPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(theme.border))
            }

            Button {
                Task { await vm.completeRegistration(skipPhoto: false, appState: appState) }
            } label: {
                primaryButtonLabel(title: "Continue", loading: vm.isLoading, color: theme.accent)
            }

            Button("Skip") {
                Task { await vm.completeRegistration(skipPhoto: true, appState: appState) }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(theme.textSecondary)
        }
        .padding(18)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(theme.textSecondary)
    }

    private func primaryButtonLabel(title: String, loading: Bool, color: Color) -> some View {
        HStack {
            if loading { ProgressView().tint(.white) }
            Text(title).fontWeight(.bold)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
        .background(color.gradient)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct ScopeSelectorSheet: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var department: String = AcademicScope.canonicalDisplayDepartment(for: AcademicScope.defaultScope.department)
    @State private var year: String = AcademicScope.defaultScope.year
    @State private var term: String = AcademicScope.defaultScope.term
    @State private var cloudScopeKeys: [String] = []
    @State private var isCheckingScopes: Bool = false

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    private var previewScope: AcademicScope {
        AcademicScope(
            department: department,
            program: nil,
            year: AcademicScope.isPreparatory(department) ? "prep" : year,
            term: term
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(appState.t("scope_dept")) {
                    Picker(appState.t("scope_dept"), selection: $department) {
                        ForEach(AcademicScope.allDepartments, id: \.self) { dep in
                            Text(dep).tag(dep)
                        }
                    }
                }
                if !AcademicScope.isPreparatory(department) {
                    Section(appState.t("scope_year")) {
                        Picker(appState.t("scope_year"), selection: $year) {
                            ForEach(AcademicScope.years, id: \.value) { y in
                                Text(appState.language == .arabic ? y.labelAr : y.labelEn).tag(y.value)
                            }
                        }
                    }
                }
                Section(appState.t("scope_term")) {
                    Picker(appState.t("scope_term"), selection: $term) {
                        ForEach(AcademicScope.terms, id: \.value) { t in
                            Text(appState.language == .arabic ? t.labelAr : t.labelEn).tag(t.value)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section(appState.language == .arabic ? "معاينة النطاق المختار" : "Selected Scope Preview") {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(previewScope.displayBotName)
                                .font(.headline)
                            Text(previewScope.scopeKey)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if isCheckingScopes {
                            ProgressView().scaleEffect(0.8)
                        } else if !cloudScopeKeys.isEmpty {
                            let exists = cloudScopeKeys.contains(previewScope.scopeKey)
                            Text(exists ? (appState.language == .arabic ? "متاح ✅" : "Available ✅")
                                        : (appState.language == .arabic ? "جديد / فارغ" : "Empty"))
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background((exists ? Color.green : Color.orange).opacity(0.16))
                                .foregroundStyle(exists ? .green : .orange)
                                .clipShape(Capsule())
                        }
                    }
                }

                if !cloudScopeKeys.isEmpty {
                    Section(appState.language == .arabic ? "الأقسام النشطة على السحابة" : "Active Cloud Scopes") {
                        ForEach(cloudScopeKeys, id: \.self) { key in
                            Button {
                                let parsed = AcademicScope(scopeKey: key)
                                department = parsed.department
                                year = parsed.year == "prep" ? "first" : parsed.year
                                term = parsed.term
                                HapticService.selection()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(AcademicScope.buildDisplayName(scopeKey: key))
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                        Text(key)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if previewScope.scopeKey == key {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(theme.accent)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(appState.t("scope_title"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(appState.t("cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(appState.t("scope_continue")) {
                        appState.applyScope(previewScope)
                        HapticService.notify(.success)
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
            .onAppear {
                department = AcademicScope.canonicalDisplayDepartment(for: appState.scope.department)
                year = appState.scope.year == "prep" ? "first" : (appState.scope.year.isEmpty ? "second" : appState.scope.year)
                term = appState.scope.term.isEmpty ? "term2" : appState.scope.term
            }
            .task {
                isCheckingScopes = true
                cloudScopeKeys = (try? await FirebaseRTDBService.shared.fetchAllScopeKeys()) ?? []
                isCheckingScopes = false
            }
        }
    }
}

extension View {
    func inputStyle(theme: AppTheme) -> some View {
        self
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(theme.surfaceElevated)
            .foregroundStyle(theme.textPrimary)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(theme.border))
    }
}
