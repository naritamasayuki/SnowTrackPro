import SwiftUI

/// 初回起動時に使い方・バックグラウンド位置情報の理由・プライバシー方針を案内する3ステップオンボーディング
struct OnboardingView: View {
    var onComplete: () -> Void
    @State private var currentPage: Int = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if currentPage < 3 {
                    Button("onboarding.skip") {
                        withAnimation {
                            currentPage = 3
                        }
                    }
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                }
            }

            TabView(selection: $currentPage) {
                onboardingPage(
                    icon: "figure.skiing.downhill",
                    iconColor: Color(red: 0.0, green: 0.92, blue: 0.98),
                    titleKey: "onboarding.page1.title",
                    descriptionKey: "onboarding.page1.description",
                    tag: 0
                )
                onboardingPage(
                    icon: "location.fill.viewfinder",
                    iconColor: .green,
                    titleKey: "onboarding.page2.title",
                    descriptionKey: "onboarding.page2.description",
                    tag: 1
                )
                onboardingPage(
                    icon: "mountain.2.fill",
                    iconColor: .yellow,
                    titleKey: "onboarding.page3.title",
                    descriptionKey: "onboarding.page3.description",
                    tag: 2
                )
                onboardingPage(
                    icon: "sparkles.rectangle.stack.fill",
                    iconColor: .cyan,
                    titleKey: "onboarding.page4.title",
                    descriptionKey: "onboarding.page4.description",
                    tag: 3
                )
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            Button {
                if currentPage < 3 {
                    withAnimation {
                        currentPage += 1
                    }
                } else {
                    onComplete()
                }
            } label: {
                Text(currentPage < 3 ? "onboarding.next" : "onboarding.start")
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Color(red: 0.0, green: 0.92, blue: 0.98), in: Capsule())
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
            .padding(.top, 12)
        }
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private func onboardingPage(
        icon: String,
        iconColor: Color,
        titleKey: LocalizedStringKey,
        descriptionKey: LocalizedStringKey,
        tag: Int
    ) -> some View {
        ScrollView {
            VStack(spacing: 24) {
                Spacer(minLength: 40)

                Image(systemName: icon)
                    .font(.system(size: 64))
                    .foregroundStyle(iconColor)
                    .frame(width: 120, height: 120)
                    .background(iconColor.opacity(0.15), in: Circle())

                Text(titleKey)
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)

                Text(descriptionKey)
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.horizontal, 12)

                Spacer(minLength: 24)
            }
            .padding(.horizontal, 24)
        }
        .tag(tag)
    }
}
