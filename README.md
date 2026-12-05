# DeepTicker 📈

A privacy-focused, AI-powered iOS investment portfolio tracker that helps you monitor your stock investments and get intelligent market insights.

## 📸 Screenshots

### My Investment
![Screenshot - My Investment](Screenshots/Screenshot%20-%20My%20Investment.png)

Track holdings, returns, and daily movement.

### AI Insights
![Screenshot - AI Insights](Screenshots/Screenshot%20-%20AI%20Insights.png)

Provider-selected portfolio summary and stock-level insights.

### Settings
![Screenshot - Settings](Screenshots/Screenshot%20-%20Settings.png)

Configure API keys, prompts, and data sources.

## 🌟 Features

### Portfolio Management
- **Track Your Investments**: Add stocks with purchase price, quantity, and date
- **Real-Time Updates**: Live stock prices and market data
- **Performance Analytics**: Daily gains/losses, total returns, and portfolio health
- **Smart Caching**: Efficient data management for optimal performance

### Strategy Lab and market brief (free, no API key)
- **Live paper-trading accounts** from [taskin.app/strategy-lab](https://taskin.app/strategy-lab), ranked against buy-and-hold SPY
- **Daily AI market brief** written once on Taskin's servers and shared by every user
- **Your holdings, matched on the device** against each account's positions, next-day orders and the brief
- **Offline-friendly**: responses are saved with their ETag, revalidated only after they expire, and shown from the saved copy when the network is down

### Performance tracking and alerts
- **Performance over time**: one snapshot a day, charted against SPY, with drawdown and 7/30-day change
- **Alerts**: large daily moves, a fall from the portfolio's peak, and holdings that appear in Strategy Lab plans or the market brief
- **Optional notifications**, off until you turn them on

### AI spending control
- AI requests are billed to your own key, so the app reuses a result until an interval you choose has passed (12 hours by default) or your holdings change
- Refreshing prices never triggers AI requests on its own schedule; tapping refresh on the AI Insights tab always runs a new analysis
- Settings → Tracking & Alerts shows how many requests ran and how many were saved today

### AI-Powered Insights
- **Multiple AI Providers**: Choose from DeepSeek, OpenAI, Qwen, or OpenRouter
- **Custom Prompts**: Personalize AI analysis with custom prompt templates
- **Market Analysis**: 
  - Profit confidence predictions
  - Risk assessments
  - Movement predictions with JSON formatting
  - Comprehensive portfolio overviews

### Privacy & Security
- **Local-First**: All portfolio data stored securely on your device
- **Keychain Security**: API keys protected with iOS Keychain
- **No Tracking**: Zero collection of personal data
- **Full Control**: Complete ownership of your financial information

### Modern iOS Experience
- **SwiftUI Interface**: Native iOS design with smooth animations
- **Liquid Glass Effects**: Modern, translucent design elements
- **Dark/Light Mode**: Automatic theme adaptation
- **Accessibility**: VoiceOver and accessibility feature support

## 🚀 Getting Started

### Prerequisites
- iOS 26.0 or later
- Xcode 26 or later (for development)

### Quick Start
1. Clone the repo and open in Xcode
2. Open the Strategy Lab tab. It works straight away, with no key
3. Add a stock in My Investment by typing its ticker. Prices are the latest daily close from taskin.app, with no key needed
4. Optional: add a market-data key (Settings → Data & API Settings) for live prices and search by company name
5. For AI analysis of your holdings, add an AI provider key the same way and open AI Insights

### API Keys Setup
The app ships with no API keys. The Strategy Lab tab and end-of-day prices need none. Live prices and AI analysis for your own holdings use keys you supply; they are stored in the iOS Keychain and never committed to this repository (`Secrets.plist` is git-ignored; see `docs/Secrets.plist.template`).

#### For live prices and name search (optional; one is enough)
- **Alpha Vantage**: Stock market data ([Get Your Key](https://www.alphavantage.co/support/#api-key))
- **RapidAPI (Yahoo Finance)**: Alternative market data ([Get Your Key](https://rapidapi.com/hub))

#### For AI analysis (optional)
- **DeepSeek**: Primary AI analysis provider ([Get Your Key](https://platform.deepseek.com/api_keys))
- **OpenAI**: Alternative AI provider ([Get Your Key](https://platform.openai.com/api-keys))
- **Qwen**: Alibaba's AI model ([Get Your Key](https://modelstudio.console.alibabacloud.com/#/api-key))
- **OpenRouter**: Multi-model AI access ([Get Your Key](https://openrouter.ai/settings/keys))

You can also set keys as environment variables for development (Product → Scheme → Edit Scheme… → Arguments → Environment Variables).

## 🤖 AI Integration

### Supported Providers

| Provider   | Description                        |
|------------|----------------------------------|
| DeepSeek   | Primary AI with deep portfolio insights |
| OpenAI     | Alternative AI for analysis       |
| Qwen       | Alibaba's AI model                |
| OpenRouter | Multi-model AI gateway            |

Default selection: If a valid DeepSeek key is present, DeepSeek is auto-selected. If no provider is available or selected, the AI Insights tab shows neutral empty states until you choose a provider.

## 📱 Usage

### Getting AI Insights
1. Ensure at least one provider API key is configured (DeepSeek recommended)
2. Open AI Insights — DeepSeek auto-selects if the key is valid
3. Tap Refresh to force a fresh fetch as needed

## 🧰 Troubleshooting
- AI Insights shows no data: Ensure a provider key is configured. DeepSeek auto-selects if valid; otherwise select a provider manually, verify network, and tap Refresh.
- Provider selected but insights not updating: Tap Refresh; check API key validity and any rate limits.
- Prices look a day old: without a market-data key, prices are the latest daily close from taskin.app. Add a key in Settings for live prices.

## 🔒 Privacy & Security
- **Local-First**: All portfolio data stored securely on your device
- **Keychain Security**: API keys protected with iOS Keychain
- **No Server Uploads**: Portfolio data and positions are never transmitted to our servers. Only essential requests are sent to third-party APIs for market data and AI analysis.
- **Taskin**: Strategy Lab and market-brief data is the same public download for everyone, compared with your holdings on the device. For end-of-day prices the app sends your ticker symbols only, never quantities or costs.
- **No Tracking**: Zero collection of personal data
- **Full Control**: Complete ownership of your financial information

## 📬 Contact & Feedback

For support, bug reports, and feature requests, feel free to reach out to the developer:

- **Primary Contact:** support@taskin.app
- You can also open issues or discussions on GitHub for bugs, suggestions, or to collaborate.
- Your feedback is greatly appreciated and helps shape future releases of DeepTicker.
- For prompt or data-related feature requests or privacy concerns, please contact directly.

## 🧪 Development

```sh
xcodebuild -project DeepTicker.xcodeproj -scheme DeepTicker \
  -destination 'platform=iOS Simulator,name=iPhone 17' test
```

Unit tests cover the Taskin client (caching, ETag revalidation, offline fallback), holdings matching, performance maths, alert rules and the AI cost policy.

*Last Updated: December 5, 2026*
