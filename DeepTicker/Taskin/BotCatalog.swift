import Foundation

/// Plain-English name and description for each Strategy Lab account.
///
/// Keyed by the `strategy` identifier, which is stable; the API's own `name`
/// field is in Chinese and can be renamed by an admin at any time.
nonisolated struct BotProfile: Sendable, Hashable {
    let icon: String
    let name: String
    let role: String
    let style: String
}

nonisolated enum BotCatalog {
    static func profile(strategy: String, fallbackName: String) -> BotProfile {
        profiles[strategy] ?? BotProfile(icon: "📊", name: fallbackName, role: "Strategy account", style: "")
    }

    static func profile(for bot: LabBot) -> BotProfile {
        profile(strategy: bot.strategy, fallbackName: bot.name)
    }

    /// The "+ AI" twins have an AI model review each pick before the open.
    static func usesAIReview(_ strategy: String) -> Bool {
        strategy.hasPrefix("ai_")
    }

    private static let profiles: [String: BotProfile] = [
        "buy_and_hold": BotProfile(icon: "📌", name: "Buy & Hold (Benchmark)", role: "The yardstick", style: "Buys SPY on day one and holds. Every other account has to beat this to matter."),
        "ensemble_consensus": BotProfile(icon: "🧠", name: "Ensemble (Consensus)", role: "The committee", style: "Only trades when several independent accounts agree on the same stock the same day."),
        "adaptive_blend": BotProfile(icon: "🎼", name: "Maestro (Adaptive Blend)", role: "The conductor", style: "Gives more money to the accounts that have been working lately and benches the ones that have been losing."),
        "adaptive_blend_v2": BotProfile(icon: "🎻", name: "Maestro 2 (Disciplined Blend)", role: "The conductor, with trading discipline", style: "Maestro's picks, but it never chases a stock that has already run far above its 20-day average."),
        "ai_adaptive_blend": BotProfile(icon: "🤖", name: "Maestro + AI", role: "The conductor, with an AI second opinion", style: "Maestro's picks, each reviewed by an AI model that can approve, halve or veto it."),
        "momentum_gap": BotProfile(icon: "⚡", name: "Momentum Gap (Intraday)", role: "The day trader", style: "Gap-ups on heavy volume, in and out the same day."),
        "turtle_breakout": BotProfile(icon: "🐢", name: "Trend Breakout (Turtle)", role: "The trend follower", style: "Buys new 20-day highs, lets winners run and cuts losers fast."),
        "ai_turtle_breakout": BotProfile(icon: "🤖", name: "Trend Breakout + AI", role: "The trend follower, with an AI second opinion", style: "Trend Breakout's picks, each reviewed by an AI model before the open."),
        "rsi_mean_reversion": BotProfile(icon: "🎯", name: "Mean Reversion (RSI)", role: "The dip buyer", style: "Buys oversold pullbacks, but only inside an established uptrend."),
        "ai_rsi_mean_reversion": BotProfile(icon: "🤖", name: "Mean Reversion + AI", role: "The dip buyer, with an AI second opinion", style: "Mean Reversion's picks, each reviewed by an AI model before the open."),
        "rsi_dip_buyer": BotProfile(icon: "🪂", name: "Market-Dip Buyer", role: "The patient dip buyer", style: "Buys oversold pullbacks only when the whole market has just pulled back; otherwise waits in cash."),
        "dual_momentum": BotProfile(icon: "🔁", name: "Dual Momentum", role: "The rotator", style: "Owns the strongest asset, and only when its own trend is up."),
        "low_volatility": BotProfile(icon: "🛡️", name: "Low Volatility", role: "The defender", style: "Owns the calmest stocks. Boring on purpose."),
        "sector_rotation": BotProfile(icon: "🧭", name: "Sector Rotation", role: "The macro allocator", style: "Follows money into the strongest sectors using SPDR ETFs."),
        "quality_value": BotProfile(icon: "🏛️", name: "Quality Value", role: "The long-term owner", style: "Excellent businesses at fair prices, held patiently."),
        "deep_value": BotProfile(icon: "🔍", name: "Deep Value (Contrarian)", role: "The contrarian", style: "Buys what the market has thrown away when the numbers say it is cheap."),
        "can_slim": BotProfile(icon: "🚀", name: "Growth Breakout (CAN SLIM)", role: "The growth hunter", style: "Accelerating earnings plus a breakout to new highs on volume."),
        "kline_reversal": BotProfile(icon: "🕯️", name: "K-Line Reversal (Candlesticks)", role: "The chart reader", style: "Buys bullish candlestick reversal patterns at the end of a pullback, inside an uptrend."),
        "opt_trend_spread": BotProfile(icon: "📈", name: "Options · Trend Call Spread", role: "The options trend rider", style: "Expresses an uptrend with a defined-risk bull call spread instead of buying shares."),
        "opt_regime_spread": BotProfile(icon: "🧮", name: "Options · Market Timing Spread", role: "The options regime switcher", style: "Bullish spread above the 200-day average, bearish spread below it."),
    ]
}
