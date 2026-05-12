import SwiftUI

struct ToastItem: Equatable {
    let message: String
    let isError: Bool
}

struct ToastOverlay: View {
    let item: ToastItem

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: item.isError ? "exclamationmark.triangle" : "checkmark.circle")
                .font(.system(size: 12))
            Text(item.message)
                .font(.system(size: 12))
        }
        .foregroundStyle(item.isError ? Color.appError : Color.appSuccess)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.appSurface)
                .overlay {
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(item.isError ? Color.appError.opacity(0.4) : Color.appSuccess.opacity(0.4))
                }
        )
        .padding(.top, 4)
    }
}

extension View {
    func toastOverlay(_ item: Binding<ToastItem?>) -> some View {
        overlay(alignment: .top) {
            if let toast = item.wrappedValue {
                ToastOverlay(item: toast)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: item.wrappedValue)
    }
}

func showToast(_ message: String, isError: Bool = false, storage: Binding<ToastItem?>) {
    storage.wrappedValue = ToastItem(message: message, isError: isError)
    DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
        storage.wrappedValue = nil
    }
}
