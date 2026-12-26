import SwiftUI

struct OnboardingView: View {
    let onStartFresh: () -> Void
    let onTrySampleData: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image("BrandLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

            VStack(spacing: 8) {
                Text("MoneyPsychology")
                    .font(.largeTitle.bold())
                    .foregroundStyle(SleekBluePalette.darkBlueInk)
                Text("Private, local-first wealth, budget, markets, and retirement planning.")
                    .font(.body)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            VStack(alignment: .leading, spacing: 14) {
                Label("See your budget and net worth at a glance", systemImage: "chart.pie.fill")
                Label("Plan loans and retirement", systemImage: "hourglass")
                Label("Your entries stay on this iPhone", systemImage: "lock.fill")
            }
            .font(.subheadline)
            .foregroundStyle(SleekBluePalette.darkBlueInk)

            Spacer()

            VStack(spacing: 12) {
                Button(action: onStartFresh) {
                    Text("Start with my own data")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(SleekBluePalette.royalBlue, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .foregroundStyle(SleekBluePalette.softSkyTint)
                }

                Button(action: onTrySampleData) {
                    Text("Try with sample data")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(SleekBluePalette.softSkyTint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(SleekBluePalette.borderBlue, lineWidth: 1)
                        )
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .background(SleekBluePalette.crispIceBlue.ignoresSafeArea())
    }
}
