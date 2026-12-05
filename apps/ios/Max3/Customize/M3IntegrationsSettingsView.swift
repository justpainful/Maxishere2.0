import SwiftUI

/// Settings > Integrations: GitHub username, Discord user id (Lanyard, which
/// also carries Spotify), weather place. All stored on this device only.
struct M3IntegrationsSettingsView: View {
  @Environment(IntegrationsStore.self) private var integrations
  @State private var github = ""
  @State private var discord = ""
  @State private var city = ""
  @State private var isLooking = false
  @State private var cityFailed = false

  var body: some View {
    List {
      if integrations.isDemo {
        Section {
          Label("max3.integrations.demo", systemImage: "theatermasks")
            .foregroundStyle(MaxTokens.Role.text2)
        }
      }

      Section {
        TextField(text: $github) {
          Text("max3.integrations.github.placeholder")
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .onSubmit { save() }
      } header: {
        Label("max3.widget.github", systemImage: "chevron.left.forwardslash.chevron.right")
      } footer: {
        Text("max3.integrations.github.footer")
      }

      Section {
        TextField(text: $discord) {
          Text("max3.integrations.discord.placeholder")
        }
        .keyboardType(.numberPad)
        .onSubmit { save() }
      } header: {
        Label("max3.widget.discord", systemImage: "gamecontroller")
      } footer: {
        Text("max3.integrations.discord.footer")
      }

      Section {
        HStack {
          TextField(text: $city) {
            Text("max3.integrations.weather.placeholder")
          }
          .onSubmit { lookUpCity() }
          if isLooking {
            ProgressView()
          } else if !integrations.weatherCity.isEmpty {
            Text(verbatim: integrations.weatherCity)
              .foregroundStyle(MaxTokens.Role.text2)
          }
        }
        Button("max3.integrations.weather.find") { lookUpCity() }
          .disabled(city.trimmingCharacters(in: .whitespaces).isEmpty || isLooking || integrations.isDemo)
        if !integrations.weatherCity.isEmpty {
          Button("max3.integrations.weather.clear", role: .destructive) {
            integrations.clearWeatherPlace()
          }
        }
      } header: {
        Label("max3.widget.weather", systemImage: "cloud.sun")
      } footer: {
        if cityFailed {
          Text("max3.integrations.weather.notFound")
            .foregroundStyle(MaxTokens.Role.danger)
        } else {
          Text("max3.integrations.weather.footer")
        }
      }

      Section {
        Button("max3.integrations.save") { save() }
          .disabled(integrations.isDemo)
      }
    }
    .listStyle(.insetGrouped)
    .navigationTitle(Text("max3.settings.integrations"))
    .navigationBarTitleDisplayMode(.inline)
    .onAppear {
      github = integrations.githubUsername
      discord = integrations.discordUserID
      city = integrations.weatherCity
    }
  }

  private func save() {
    guard !integrations.isDemo else { return }
    integrations.githubUsername = github.trimmingCharacters(in: .whitespacesAndNewlines)
    integrations.discordUserID = discord.trimmingCharacters(in: .whitespacesAndNewlines)
    Task {
      await integrations.refreshGitHub()
      await integrations.refreshDiscord()
    }
  }

  private func lookUpCity() {
    guard !integrations.isDemo else { return }
    isLooking = true
    cityFailed = false
    Task {
      let found = await integrations.setWeatherPlace(city: city)
      isLooking = false
      cityFailed = !found
    }
  }
}
