--!strict
-- Thin wrapper over Roblox's AnalyticsService. Everything logged here shows up
-- in Creator Hub > Analytics with no extra setup:
--   Onboarding  how far new players get (joined > first dream > first stamp > first escape)
--   Economy     where Mall Tokens come from and where they go
--   Custom      how dreams end, for tuning difficulty
-- Logging must never break the game, so every call is wrapped and runs on its own thread.

local AnalyticsService = game:GetService("AnalyticsService")

local Analytics = {}

Analytics.CURRENCY = "MallTokens"

local function try(call: () -> ())
	task.spawn(function()
		pcall(call)
	end)
end

function Analytics.onboarding(player: Player, step: number, name: string)
	try(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, step, name)
	end)
end

-- kind is one of Enum.AnalyticsEconomyTransactionType's names, or a word of our own.
function Analytics.earned(player: Player, amount: number, balance: number, kind: string, sku: string?)
	if amount <= 0 then
		return
	end
	try(function()
		AnalyticsService:LogEconomyEvent(player, Enum.AnalyticsEconomyFlowType.Source, Analytics.CURRENCY, amount, balance, kind, sku)
	end)
end

function Analytics.spent(player: Player, amount: number, balance: number, sku: string)
	if amount <= 0 then
		return
	end
	try(function()
		AnalyticsService:LogEconomyEvent(
			player,
			Enum.AnalyticsEconomyFlowType.Sink,
			Analytics.CURRENCY,
			amount,
			balance,
			Enum.AnalyticsEconomyTransactionType.Shop.Name,
			sku
		)
	end)
end

function Analytics.event(player: Player, name: string, value: number?)
	try(function()
		AnalyticsService:LogCustomEvent(player, name, value)
	end)
end

return Analytics
