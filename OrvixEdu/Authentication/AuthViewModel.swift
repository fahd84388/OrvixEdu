import Foundation
import Combine
import UIKit

enum AuthMode: String, CaseIterable {
    case register
    case login
}

enum AuthStep {
    case form
    case otp
    case photo
}

@MainActor
final class AuthViewModel: ObservableObject {
    @Published var mode: AuthMode = .register
    @Published var step: AuthStep = .form

    // Registration fields
    @Published var accountType: AccountType = .student
    @Published var fullName: String = ""
    @Published var email: String = ""
    @Published var phone: String = ""
    @Published var password: String = ""
    @Published var gender: String = ""
    @Published var department: String = ""
    @Published var program: String = ""
    @Published var year: String = ""
    @Published var otpCode: String = ""
    @Published var photoBase64DataURL: String = ""

    // Login fields
    @Published var loginEmail: String = ""
    @Published var loginPassword: String = ""

    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    @Published var infoMessage: String?

    var availablePrograms: [String] {
        AcademicScope.shoubraDepartments.first { $0.name == department }?.programs ?? []
    }

    var isBasicDepartment: Bool {
        department == "Department of Basic Engineering Sciences"
    }

    var isNameValid: Bool {
        let s = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return false }
        let hasArabic = s.range(of: "[\\u0600-\\u06FF\\u0750-\\u077F\\u08A0-\\u08FF]", options: .regularExpression) != nil
        if hasArabic { return false }
        let letterCount = s.filter { $0.isASCII && $0.isLetter }.count
        return letterCount >= 2 && s.range(of: "^[A-Za-z][A-Za-z\\s.'-]{1,}$", options: .regularExpression) != nil
    }

    var isRegisterEmailValid: Bool {
        let clean = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return clean.range(of: "^[^@\\s]+@feng\\.bu\\.edu\\.eg$", options: .regularExpression) != nil
    }

    var isRegistrationFormValid: Bool {
        let passOk = password.trimmingCharacters(in: .whitespacesAndNewlines).count >= 6
        let genderOk = !gender.isEmpty
        let academicOk: Bool
        if accountType == .teacher {
            academicOk = true
        } else if isBasicDepartment {
            academicOk = !department.isEmpty
        } else {
            academicOk = !department.isEmpty && !program.isEmpty && !year.isEmpty
        }
        return isNameValid && isRegisterEmailValid && passOk && genderOk && academicOk
    }

    func prefill(from user: OrvixUser?) {
        guard let user else { return }
        accountType = user.accountType == "teacher" ? .teacher : .student
        fullName = user.name
        email = user.email
        phone = user.phone
        gender = user.gender
        department = user.department
        program = user.program
        year = user.year
        photoBase64DataURL = user.photo
        loginEmail = user.email
    }

    func sendVerificationCode() async {
        errorMessage = nil
        infoMessage = nil
        guard isRegistrationFormValid else {
            errorMessage = "Please complete all required fields with a valid @feng.bu.edu.eg email."
            return
        }
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        isLoading = true
        defer { isLoading = false }
        do {
            try await WorkerAPIService.shared.sendOTP(email: cleanEmail)
            HapticService.notify(.success)
            otpCode = ""
            step = .otp
            infoMessage = "Verification code sent to your Outlook inbox."
        } catch {
            HapticService.notify(.error)
            errorMessage = error.localizedDescription
        }
    }

    func verifyCode() async {
        errorMessage = nil
        let cleanCode = otpCode.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        guard cleanCode.count == 6 else {
            errorMessage = "Please enter the 6-digit verification code."
            return
        }
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        isLoading = true
        defer { isLoading = false }
        do {
            try await WorkerAPIService.shared.verifyOTP(email: cleanEmail, code: cleanCode)
            HapticService.notify(.success)
            step = .photo
        } catch {
            HapticService.notify(.error)
            errorMessage = error.localizedDescription
        }
    }

    func setPickedImage(_ image: UIImage) {
        let size = CGSize(width: 256, height: 256)
        let minDim = min(image.size.width, image.size.height)
        let origin = CGPoint(x: (image.size.width - minDim) / 2, y: (image.size.height - minDim) / 2)
        let renderer = UIGraphicsImageRenderer(size: size)
        let cropped = renderer.image { _ in
            let drawRect = CGRect(
                x: -origin.x * (size.width / minDim),
                y: -origin.y * (size.height / minDim),
                width: image.size.width * (size.width / minDim),
                height: image.size.height * (size.height / minDim)
            )
            image.draw(in: drawRect)
        }
        if let jpeg = cropped.jpegData(compressionQuality: 0.82) {
            photoBase64DataURL = "data:image/jpeg;base64,\(jpeg.base64EncodedString())"
        }
    }

    func completeRegistration(skipPhoto: Bool, appState: AppState) async {
        errorMessage = nil
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let username = cleanEmail.components(separatedBy: "@").first ?? cleanEmail
        let isTeacher = accountType == .teacher
        let resolvedScope: AcademicScope = isTeacher ? appState.scope : AcademicScope(
            department: department,
            program: isBasicDepartment ? nil : program,
            year: isBasicDepartment ? "prep" : year,
            term: appState.scope.term
        )

        let draft = OrvixUser(
            name: fullName.trimmingCharacters(in: .whitespacesAndNewlines),
            username: username,
            email: cleanEmail,
            phone: phone.trimmingCharacters(in: .whitespacesAndNewlines),
            gender: gender,
            accountType: isTeacher ? "teacher" : "student",
            department: isTeacher ? "" : department,
            program: (isTeacher || isBasicDepartment) ? "" : program,
            year: (isTeacher || isBasicDepartment) ? "" : year,
            role: nil,
            photo: skipPhoto ? "" : photoBase64DataURL,
            verified: true,
            scope: resolvedScope,
            scopeKey: resolvedScope.scopeKey,
            registeredAt: Date().timeIntervalSince1970 * 1000
        )

        isLoading = true
        defer { isLoading = false }
        let finalUser = (try? await WorkerAPIService.shared.register(user: draft, password: password)) ?? draft
        HapticService.notify(.success)
        appState.saveAuthenticatedUser(finalUser, password: password)
    }

    func signIn(appState: AppState) async {
        errorMessage = nil
        let cleanEmail = loginEmail.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isOwner = AppConfig.ownerEmails.contains(cleanEmail)
        let validEmail = isOwner || cleanEmail.range(of: "^[^@\\s]+@feng\\.bu\\.edu\\.eg$", options: .regularExpression) != nil
        guard validEmail else {
            errorMessage = "Please enter a valid @feng.bu.edu.eg email."
            return
        }
        guard !loginPassword.isEmpty else {
            errorMessage = "Please enter your password."
            return
        }
        isLoading = true
        defer { isLoading = false }
        do {
            var user = try await WorkerAPIService.shared.login(email: cleanEmail, password: loginPassword)
            if isOwner && (user.role ?? "").isEmpty {
                user.role = "admin"
            }
            HapticService.notify(.success)
            appState.saveAuthenticatedUser(user, password: loginPassword)
        } catch {
            HapticService.notify(.error)
            errorMessage = error.localizedDescription
        }
    }

    func saveProfileEdits(appState: AppState) async {
        guard var current = appState.user else { return }
        guard isNameValid else {
            errorMessage = "Please write your name in English letters only (A-Z)."
            return
        }
        isLoading = true
        defer { isLoading = false }
        current.name = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        current.phone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        current.gender = gender
        current.accountType = accountType.rawValue
        if accountType != .teacher {
            current.department = department
            current.program = isBasicDepartment ? "" : program
            current.year = isBasicDepartment ? "prep" : year
        }
        try? await WorkerAPIService.shared.updateProfile(
            email: current.email,
            password: appState.currentPassword,
            updates: [
                "name": current.name,
                "phone": current.phone,
                "gender": current.gender,
                "accountType": current.accountType,
                "department": current.department,
                "program": current.program,
                "year": current.year
            ]
        )
        appState.saveAuthenticatedUser(current, password: nil)
        HapticService.notify(.success)
    }
}
