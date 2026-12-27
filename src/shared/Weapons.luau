-- Общий перечень инструментов "BLOCKS DOWN".
-- Клиент использует названия и задержки между действиями, сервер — радиусы и дистанции.

local Weapons = {
	{ Name = "Кувалда", Kind = "Melee", Radius = 3, Range = 5, Cooldown = 0.8 },
	{ Name = "C4", Kind = "C4", Radius = 7, Range = 8, Cooldown = 0.4 },
	{ Name = "Горелка", Kind = "Burner", Radius = 0.8, Range = 8, Cooldown = 0.12 },
	{ Name = "Огнетушитель", Kind = "Extinguisher", Radius = 2, Range = 10, Cooldown = 0.5 },
	{ Name = "Дробовик", Kind = "Shotgun", Radius = 3.5, Range = 60, Cooldown = 0.8 },
	{ Name = "РПГ", Kind = "Rocket", Radius = 8, Range = 100, Cooldown = 1.5 },
	{ Name = "Динамит", Kind = "Dynamite", Radius = 6, Range = 30, Cooldown = 1 },
	{ Name = "Доски", Kind = "Planks", Radius = 0, Range = 30, Cooldown = 0.5 },
	{ Name = "Петарда", Kind = "Firecracker", Radius = 2, Range = 5, Cooldown = 0.7 },
}

return Weapons
