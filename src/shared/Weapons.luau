-- Общий перечень инструментов "BLOCKS DOWN".
-- Сейчас доступны только четыре слота; клиент и сервер используют один список.

local Weapons = {
	{ Name = "Кувалда", Kind = "Melee", Radius = 2.5, Range = 5, Cooldown = 0.8 },
	{ Name = "C4", Kind = "C4", Radius = 7, Range = 8, Cooldown = 0.4 },
	{ Name = "Горелка", Kind = "Burner", Radius = 0.8, Range = 8, Cooldown = 0.12 },
	{ Name = "Огнетушитель", Kind = "Extinguisher", Radius = 2, Range = 10, Cooldown = 0.5 },
}

return Weapons
