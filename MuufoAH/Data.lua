-- Replaced every hour by Update-Prices.ps1 with the auction snapshot the GitHub job publishes.
-- Shape: MuufoAH_PriceData = { t = <snapshot unix time>, house = "<house name>", p = { [itemID] = { unitPrice, quantity, listings } } }
MuufoAH_PriceData = MuufoAH_PriceData or nil
