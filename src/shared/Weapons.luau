-- Общий перечень инструментов "BLOCKS DOWN".
-- Пять слотов; клиент и сервер используют один список.

local Weapons = {
	{ Name = "Кувалда", Kind = "Melee", Radius = 2.5, Range = 5, Cooldown = 0.8 },
	{ Name = "C4", Kind = "C4", Radius = 9.5, Range = 8, Cooldown = 0.4 },
	{ Name = "Горелка", Kind = "Burner", Radius = 0.8, Range = 8, Cooldown = 0.12 },
	{ Name = "Огнетушитель", Kind = "Extinguisher", Radius = 2, Range = 10, Cooldown = 0.5 },
	{ Name = "RPG", DisplayName = "РПГ", Kind = "Rocket", Radius = 10.5, Range = 100, Cooldown = 1.0 },
}

return Weapons
