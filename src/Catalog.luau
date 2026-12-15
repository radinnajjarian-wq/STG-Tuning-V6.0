-- Illustrative UI profiles, not manufacturer specifications.
-- Per-row fields: display name, cylinders, liters, layout, induction (false = N/A), hp, Nm.
local profiles = {
	{ "McLaren F1", 12, 6.1, "V", false, 618, 650 },
	{ "Aston Martin Valkyrie (V12)", 12, 6.5, "V", false, 1000, 740 },
	{ "Bugatti Chiron", 16, 8, "W", "Quad-Turbo", 1479, 1600 },
	{ "Lamborghini Huracán LP610-4", 10, 5.2, "V", false, 602, 560 },
	{ "Lamborghini Aventador LP700-4", 12, 6.5, "V", false, 690, 690 },
	{ "PEUGEOT 206 ENGINE", 4, 1.6, "Inline", false, 110, 147 },
	{ "Dodge Challenger Saleen SMS 570X", 8, 6.7, "V", "Supercharged", 700, 949 },
	{ "Dodge Challenger SRT Hellcat", 8, 6.2, "V", "Supercharged", 707, 880 },
	{ "Acura Integra Type R (DC2 US)", 4, 1.8, "Inline", false, 195, 176 },
	{ "Alfa Romeo Giulia Quadrifoglio", 6, 2.9, "V", "Twin-Turbo", 505, 600 },
	{ "Alpine A110", 4, 1.8, "Inline", "Turbo", 249, 320 },
	{ "Audi R8 V10 Plus", 10, 5.2, "V", false, 602, 560 },
	{ "Audi RS3 (8V facelift)", 5, 2.5, "Inline", "Turbo", 394, 480 },
	{ "BMW M3 (E46)", 6, 3.2, "Inline", false, 338, 365 },
	{ "BMW M5 (E60)", 10, 5, "V", false, 500, 520 },
	{ "BMW M2 Competition", 6, 3, "Inline", "Twin-Turbo", 405, 550 },
	{ "Chevrolet Corvette Z06 (C6)", 8, 7, "V", false, 505, 637 },
	{ "Chevrolet Camaro ZL1 (6th gen)", 8, 6.2, "V", "Supercharged", 650, 881 },
	{ "Dodge Viper GTS (2013)", 10, 8.4, "V", false, 640, 814 },
	{ "Ferrari 458 Italia", 8, 4.5, "V", false, 562, 540 },
	{ "Ferrari F12berlinetta", 12, 6.3, "V", false, 730, 690 },
	{ "Ferrari 488 GTB", 8, 3.9, "V", "Twin-Turbo", 661, 760 },
	{ "Ford Focus RS (Mk3)", 4, 2.3, "Inline", "Turbo", 350, 475 },
	{ "Ford Mustang Shelby GT350", 8, 5.2, "V", false, 526, 582 },
	{ "Ford GT (2005)", 8, 5.4, "V", "Supercharged", 550, 678 },
	{ "Honda Civic Type R (FK8 US)", 4, 2, "Inline", "Turbo", 306, 400 },
	{ "Honda S2000 (AP1 US)", 4, 2, "Inline", false, 240, 207 },
	{ "Hyundai Veloster N Performance", 4, 2, "Inline", "Turbo", 275, 353 },
	{ "Jaguar F-Type R (2015)", 8, 5, "V", "Supercharged", 550, 680 },
	{ "Lexus LFA", 10, 4.8, "V", false, 552, 480 },
	{ "Lexus IS F", 8, 5, "V", false, 416, 503 },
	{ "Lotus Elise (2005 US)", 4, 1.8, "Inline", false, 190, 187 },
	{ "Lotus Evora 400", 6, 3.5, "V", "Supercharged", 400, 410 },
	{ "Mazda MX-5 (ND2 US)", 4, 2, "Inline", false, 181, 205 },
	{ "McLaren 720S", 8, 4, "V", "Twin-Turbo", 710, 770 },
	{ "Mercedes-Benz SLS AMG", 8, 6.2, "V", false, 563, 650 },
	{ "Mitsubishi Lancer Evolution X GSR (US)", 4, 2, "Inline", "Turbo", 291, 407 },
	{ "Nissan 370Z", 6, 3.7, "V", false, 332, 366 },
	{ "Nissan GT-R (2017 US)", 6, 3.8, "V", "Twin-Turbo", 565, 633 },
	{ "Peugeot 205 GTI 1.9", 4, 1.9, "Inline", false, 128, 161 },
	{ "Porsche Carrera GT", 10, 5.7, "V", false, 603, 590 },
	{ "Porsche 911 GT3 (991.2)", 6, 4, "F", false, 500, 460 },
	{ "Renault Clio RS 200 (Mk3)", 4, 2, "Inline", false, 197, 215 },
	{ "Subaru WRX STI (2015 US)", 4, 2.5, "F", "Turbo", 305, 393 },
	{ "Toyota GR86 (US)", 4, 2.4, "F", false, 228, 250 },
	{ "Toyota GR Yaris (2020 EU)", 3, 1.6, "Inline", "Turbo", 257, 360 },
	{ "Toyota Supra Turbo (A80 US)", 6, 3, "Inline", "Twin-Turbo", 320, 427 },
	{ "Volkswagen Golf R (Mk7 EU)", 4, 2, "Inline", "Turbo", 296, 380 },
}
-- Catalog: market / make / engine or application / layout / L / induction / hp / Nm / optional fuel.
-- Representative game values, not certified specifications. Applications stay on their parent card.
local DB = {
	favorites = {},
	country = "All",
	make = "All",
	query = "",
	only = false,
	page = 1,
	countries = {
		"All",
	},
	makes = {
		"All",
	},
}
do
	local origins =
		"GB McLaren Aston Jaguar Lotus;FR Bugatti PEUGEOT Alpine Peugeot Renault;IT Lamborghini Alfa Ferrari;US Dodge Chevrolet Ford;JP Acura Honda Lexus Mazda Mitsubishi Nissan Subaru Toyota;DE Audi BMW Mercedes-Benz Porsche Volkswagen;KR Hyundai"
	local origin = {}
	for group in origins:gmatch("[^;]+") do
		local w = group:split(" ")
		for i = 2, #w do
			origin[w[i]] = w[1]
		end
	end
	local codes = ("S70/2 Cosworth-RA W16 L539-V10 L539 TU5 SMS-570X Hellcat B18C5 690T M5P BUJ DAZA S54 S85 S55 LS7 LT4 Viper-V10 F136 F140 F154 EcoBoost-2.3 Voodoo Modular-5.4 K20C1 F20C G4KH AJ133 1LR 2UR 2ZZ 2GR PE-VPS M840T M159 4B11 VQ37 VR38 XU9 M80 M97-GT3 F4R EJ257 FA24 G16E 2JZ EA888"):split(
		" "
	)
	for i, p in ipairs(profiles) do
		local m = p[1]:split(" ")[1]
		p.make = ({ Aston = "Aston Martin", Alfa = "Alfa Romeo", PEUGEOT = "Peugeot" })[m] or m
		p.country = origin[m]
		p.code = codes[i]
		p.fuel = "Petrol"
		if i == 4 then
			p.code = "Huracán V10"
		end
		if i == 6 then
			p.country = "IR"
			p.alias = "Peugeot 206 SD • 207 • Pars LX • TU5"
		end
	end
	local data = [[
IR IKCO XU7 4 1.8 N 100 153 |Samand • Peugeot 405 GLX • Pars
IR IKCO XU7P 4 1.8 N 97 146 |Pars XU7P
IR IKCO XU7JP4 4 1.8 N 110 155 |Peugeot Persia ELX
IR IKCO XU10 4 2 N 121 176
IR IKCO TU3 4 1.4 N 75 118 |206 Type 2
IR IKCO TU5P 4 1.6 N 113 144 |Tara • 207i
IR IKCO EF7 4 1.65 N 113 155 |Samand • Soren • Dena
IR IKCO EF7-CNG 4 1.65 N 100 136 CNG |Samand dual fuel
IR IKCO EF7-Turbo 4 1.65 T 150 215 |Dena Plus Turbo • Soren Turbo
IR IKCO EFP 4 1.65 N 115 158
IR IKCO EFP-Turbo 4 1.65 T 160 240 |Rira • Dena Plus
IR IKCO Paykan-OHV 4 1.6 N 65 110 |Paykan Deluxe • Paykan Kargaran • Paykan Vanet • RD • ROA
IR IKCO OHVG2 4 1.7 N 88 140 |ROA Sal
IR IKCO Rootes-1725 4 1.725 N 88 135 |Paykan Javanan
IR Saipa B3 4 1.3 N 63 103 |Pride B3 • PK
IR Saipa M13 4 1.3 N 71 108 |Pride M13 • New PK
IR Saipa M15 4 1.5 N 87 128 |Tiba • Saina • Quick • Quik
IR Saipa M15i 4 1.5 N 87 128
IR Saipa M15-Turbo 4 1.5 T 110 178 |Shahin Turbo
IR Saipa M15-GSI 4 1.5 N 90 137 |Atlas • Sahand
IR Saipa ME16 4 1.6 N 115 147 |Shahin Plus
IR Zamyad Z24 4 2.4 N 100 187 |Nissan Junior • Patroul 4 Cylinder • Patrol
IR AMC 199 6 3.3 N 128 247 |Aria • Shahin (historic)
IR Chevrolet 250 6 4.1 N 110 251 |Chevrolet Nova Iran • Buick Iran
IR Chevrolet Opel-CIH 4 2.5 N 110 185 |Chevrolet Iran
IR Cadillac Olds-350 V8 5.7 N 180 373 |Cadillac Seville Iran
IR Renault Cleon 4 1.1 N 47 79 |Renault 5 Iran • Sepand
IR Nissan P40 6 4 N 145 290 |Patroul 6 Cylinder • Patrol
IR Nissan KA24DE 4 2.4 N 150 208 |Nissan Roniz
IR Mazda ZM 4 1.6 N 106 145 |Mazda 323 Iran
IR Mazda FE 4 2 N 90 150 |Mazda B2000
IR Mitsubishi 6G74 V6 3.5 N 202 318 |Pajero Bahman
IR Peugeot XU5 4 1.6 N 92 132 |Peugeot 405 GL
IR Renault K4M 4 1.6 N 105 140 |Renault L90 • Megan Iran • Megane
IR Jeep AMC-258 6 4.2 N 112 285 |Simorgh • Jeep Ahoo • Jeep Shahbaz
IR Jeep J5 4 2.5 N 100 180 |Sahra
JP Toyota 1JZ-GTE 6 2.5 T 276 378
JP Toyota 3S-GTE 4 2 T 252 304
JP Toyota 4A-GE 4 1.6 N 158 162
JP Toyota 1UZ-FE V8 4 N 250 353
JP Toyota 1HD-FTE 6 4.2 T 202 430 Diesel
JP Toyota 1GR-FE V6 4 N 236 361
JP Toyota 1NZ-FXE 4 1.5 N 110 150 Hybrid |Prius II
JP Toyota 2ZR-FXE 4 1.8 N 134 180 Hybrid |Prius III
JP Nissan RB26DETT 6 2.6 B 276 392
JP Nissan SR20DET 4 2 T 247 275
JP Nissan TB48DE 6 4.8 N 245 400
JP Nissan VK56DE V8 5.6 N 317 522
JP Nissan VG30DETT V6 3 B 300 384
JP Honda H22A 4 2.2 N 197 219
JP Honda J35A V6 3.5 N 240 328
JP Honda C30A V6 3 N 270 285
JP Honda D16Z6 4 1.6 N 125 144
JP Mitsubishi 4G63T 4 2 T 276 400
JP Mitsubishi 6G72TT V6 3 B 320 427
JP Mitsubishi 4D56 4 2.5 T 134 314 Diesel
JP Subaru EZ30 F6 3 N 245 297
JP Subaru EN07 4 0.66 S 64 88
JP Suzuki K6A 3 0.66 T 63 103
JP Suzuki M16A 4 1.6 N 134 160
JP Mazda BP-ZE 4 1.8 N 128 149
DE BMW B58 6 3 T 382 500
DE BMW M20B25 6 2.5 N 168 222
DE BMW N54 6 3 B 300 400
DE BMW S62 V8 4.9 N 394 500
DE BMW M57 6 3 T 228 500 Diesel
DE BMW S14 4 2.3 N 192 230
DE BMW M73 V12 5.4 N 322 490
DE Mercedes-Benz OM606 6 3 T 174 330 Diesel
DE Mercedes-Benz M113K V8 5.4 S 469 700
DE Mercedes-Benz M120 V12 6 N 389 570
DE Mercedes-Benz M177 V8 4 B 503 700
DE Mercedes-Benz M139 4 2 T 416 500
DE Mercedes-Benz M104 6 3.2 N 217 310
DE Volkswagen ALH 4 1.9 T 90 210 Diesel
DE Volkswagen VR6 V6 2.8 N 174 235
DE Volkswagen EA111 4 1.4 C 158 240
DE Audi AAN 5 2.2 T 227 350
DE Audi W12 W12 6 N 444 580
DE Porsche M44 4 2.5 T 217 330
DE Porsche M96 F6 3.4 N 296 350
US Ford Coyote V8 5 N 460 569
US Ford Godzilla V8 7.3 N 430 644
US Ford PowerStroke V8 6.7 T 475 1424 Diesel
US Ford Windsor-351 V8 5.8 N 210 427
US Ford EcoBoost-3.5 V6 3.5 B 450 691
US Chevrolet LS1 V8 5.7 N 345 475
US Chevrolet LT6 V8 5.5 N 670 624
US Chevrolet ZZ632 V8 10.4 N 1004 1188
US Chevrolet Duramax-L5P V8 6.6 T 445 1234 Diesel
US Dodge Hemi-392 V8 6.4 N 485 644
US Chrysler Pentastar V6 3.6 N 292 353
US Cummins 6BT 6 5.9 T 160 542 Diesel
US Jeep AMC-242 6 4 N 190 305
AU Ford Barra-310T 6 4 T 416 565
AU Holden 308 V8 5 N 240 427
AU Holden 202 6 3.3 N 135 263
RU Lada VAZ-21213 4 1.7 N 80 127
RU Lada VAZ-21126 4 1.6 N 98 145
RU UAZ ZMZ-409 4 2.7 N 128 210
RU GAZ ZMZ-402 4 2.45 N 100 182
CN Chery SQRF4J16 4 1.6 T 194 290
CN Chery SQRF4J20 4 2 T 250 390
CN Haval GW4C20 4 2 T 215 324
CN Geely JLH-3G15TD 3 1.5 T 177 255
KR Hyundai G6DA V6 3.8 N 263 348
KR Hyundai G4FC 4 1.6 N 122 154
KR Kia G6DP V6 3.3 B 365 510
KR Hyundai D4HB 4 2.2 T 197 436 Diesel
FR Renault K7M 4 1.6 N 87 128
FR Renault F7R 4 2 N 150 185
FR Peugeot EW10 4 2 N 138 190
FR Peugeot DW10 4 2 T 136 320 Diesel
FR Peugeot EP6 4 1.6 T 200 275
FR Citroen ES9 V6 3 N 207 285
IT Fiat FIRE 4 1.2 N 69 102
IT Alfa Busso V6 3.2 N 247 300
IT Lancia Lampredi 4 2 T 212 314
IT Maserati Nettuno V6 3 B 621 730
GB Rover K-Series 4 1.8 N 118 165
GB Jaguar XK 6 4.2 N 265 384
GB Bentley L410 V8 6.75 B 505 1020
GB Rolls-Royce N74 V12 6.75 B 563 900
GB Land-Rover Td5 5 2.5 T 122 300 Diesel
GB Aston-Martin MY25-DB12-V8 V8 4 B 680 900 |Fishdih • DB12 V8
GB Aston-Martin MY25-Vanquish V12 5.2 B 825 1000 |Fishdih • Vanquish
DE BMW MY25-230i-xDrive-Coupe 4 2 T 255 400 |Fishdih • 230i xDrive Coupe
DE BMW MY25-540i-xDrive-Sedan 6 3 T 375 540 |Fishdih • 540i xDrive Sedan
DE BMW MY25-760i-xDrive-Sedan V8 4.4 B 536 750 |Fishdih • 760i xDrive Sedan
DE BMW MY25-ALPINA-B8-Gran-Coupe V8 4.4 B 612 800 |Fishdih • ALPINA B8 Gran Coupe
DE BMW MY25-M2-Coupe 6 3 B 473 550 |Fishdih • M2 Coupe
DE BMW MY25-M3-Competition-M-xDrive-Sedan 6 3 B 523 650 |Fishdih • M3 Competition M xDrive Sedan
DE BMW MY25-X1-M35i 4 2 T 312 400 |Fishdih • X1 M35i
GB Mini MY25-Cooper-S-Convertible 4 2 T 201 300 |Fishdih • Cooper S Convertible
IT Alfa-Romeo MY25-Giulia 4 2 T 280 415 |Fishdih • Giulia
US Chrysler MY25-Pacifica V6 3.6 N 287 355 |Fishdih • Pacifica
US Dodge MY25-Durango-AWD V8 5.7 N 360 529 |Fishdih • Durango AWD
US Dodge MY25-Durango-SRT-AWD V8 6.2 S 707 875 |Fishdih • Durango SRT AWD
US Dodge MY25-Hornet-AWD 4 2 T 270 400 |Fishdih • Hornet AWD
US Jeep MY25-Compass-4X4 4 2 T 200 300 |Fishdih • Compass 4X4
US Jeep MY25-Grand-Wagoneer-4x4 6 3 B 510 678 |Fishdih • Grand Wagoneer 4x4
US Jeep MY25-Wrangler-4dr-4X4 V8 6.4 N 470 637 |Fishdih • Wrangler 4dr 4X4
US RAM MY25-1500-RHO-4x4 6 3 B 540 706 |Fishdih • 1500 RHO 4x4
IT Ferrari MY25-12Cilindri-Spider V12 6.5 N 814 678 |Fishdih • 12Cilindri Spider
IT Ferrari MY25-296-GTB V6 2.9 B 654 740 |Fishdih • 296 GTB
IT Ferrari MY25-Daytona-SP3 V12 6.5 N 823 697 |Fishdih • Daytona SP3
US Ford MY25-Bronco-2.7 V6 2.7 B 315 556 |Fishdih • Bronco
US Ford MY25-Bronco-2.3 4 2.3 T 275 427 |Fishdih • Bronco
US Ford MY25-BRONCO-RAPTOR-4WD V6 3 B 400 583 |Fishdih • BRONCO RAPTOR 4WD
US Ford MY25-Bronco-Sport-Sasquatch 3 1.5 T 181 258 |Fishdih • Bronco Sport Sasquatch
US Ford MY25-F150-PICKUP-2WD V8 5 N 400 556 |Fishdih • F150 PICKUP 2WD
US Ford MY25-F150-Raptor-R V8 5.2 S 700 868 |Fishdih • F150 Raptor R
US Ford MY25-Mustang-GTD V8 5.2 S 800 900 |Fishdih • Mustang GTD
US Buick MY25-ENCORE-GX-AWD 3 1.3 T 155 236 |Fishdih • ENCORE GX AWD
US Buick MY25-ENVISION-AWD 4 2 T 228 350 |Fishdih • ENVISION AWD
US Cadillac MY25-CT4-V-2.7 4 2.7 T 320 515 |Fishdih • CT4 V
US Cadillac MY25-CT4-V-3.6 V6 3.6 B 472 603 |Fishdih • CT4 V
US Cadillac MY25-CT5-V V8 6.2 S 668 893 |Fishdih • CT5 V
US Cadillac MY25-ESCALADE-V-AWD V8 6.2 S 682 885 |Fishdih • ESCALADE V AWD
US Chevrolet MY25-COLORADO-2WD 4 2.7 T 310 583 |Fishdih • COLORADO 2WD
US Chevrolet MY25-CORVETTE-ZR1 V8 5.5 B 1064 1123 |Fishdih • CORVETTE ZR1
US Chevrolet MY25-SILVERADO-2WD V8 5.3 N 355 519 |Fishdih • SILVERADO 2WD
US Chevrolet MY25-SILVERADO-4WD V8 6.2 N 420 624 |Fishdih • SILVERADO 4WD
US Chevrolet MY25-TRAVERSE-AWD 4 2.5 T 328 442 |Fishdih • TRAVERSE AWD
JP Acura MY25-INTEGRA-1.5 4 1.5 T 200 260 |Fishdih • INTEGRA
JP Acura MY25-INTEGRA-2.0 4 2 T 320 420 |Fishdih • INTEGRA
JP Acura MY25-MDX-AWD V6 3.5 N 290 362 |Fishdih • MDX AWD
JP Acura MY25-MDX-AWD-Type-S V6 3 T 355 480 |Fishdih • MDX AWD Type-S
JP Acura MY25-RDX-AWD 4 2 T 272 380 |Fishdih • RDX AWD
JP Honda MY25-CIVIC-4Dr 4 2 N 150 180 |Fishdih • CIVIC 4Dr
JP Honda MY25-CIVIC-5Dr 4 2 T 315 420 |Fishdih • CIVIC 5Dr
KR Genesis MY25-G70-2.5 4 2.5 T 300 422 |Fishdih • G70
KR Genesis MY25-G70-3.3 V6 3.3 B 368 510 |Fishdih • G70
KR Hyundai MY25-Elantra-N 4 2 T 280 392 |Fishdih • Elantra N
KR Hyundai MY25-Palisade V6 3.8 N 291 355 |Fishdih • Palisade
KR Hyundai MY25-Sonata 4 2.5 T 290 422 |Fishdih • Sonata
GB Jaguar MY25-F-PACE-SVR V8 5 S 575 700 |Fishdih • F-PACE SVR
GB Land-Rover MY25-Defender-110 V8 5 S 525 625 |Fishdih • Defender 110
GB Land-Rover MY25-Range-Rover V8 4.4 B 530 750 |Fishdih • Range Rover
KR Kia MY25-K4 4 1.6 T 190 264 |Fishdih • K4
GB Lotus MY25-Emira V6 3.5 S 400 420 |Fishdih • Emira
IT Maserati MY25-Grancabrio-Trofeo V6 3 B 542 650 |Fishdih • Grancabrio Trofeo
JP Mazda MY25-CX-30 4 2.5 T 227 420 |Fishdih • CX-30
JP Mazda MY25-CX-90 6 3.3 T 340 500 |Fishdih • CX-90
JP Mazda MY25-MX-5 4 2 N 181 205 |Fishdih • MX-5
DE Mercedes-Benz MY25-AMG-CLE-53-4MATIC+-(convertible) 6 2.999 T 443 560 |Fishdih • AMG CLE 53 4MATIC+ (convertible)
DE Mercedes-Benz MY25-AMG-G-63 V8 3.982 B 577 850 |Fishdih • AMG G 63
DE Mercedes-Benz MY25-S-680-4MATIC-Maybach V12 5.98 B 621 1000 |Fishdih • S 680 4MATIC Maybach
JP Nissan MY25-FRONTIER-2WD-S V6 3.8 N 310 381 |Fishdih • FRONTIER 2WD S
JP Nissan MY25-ROGUE-AWD-ROCK-CREEK 3 1.5 T 201 305 |Fishdih • ROGUE AWD ROCK CREEK
JP Nissan MY25-Z-NISMO V6 3 B 420 520 |Fishdih • Z NISMO
IT Pagani MY25-Utopia V12 6 B 864 1100 |Fishdih • Utopia
DE Porsche MY25-718-Cayman-GT4RS F6 4 N 493 450 |Fishdih • 718 Cayman GT4RS
DE Porsche MY25-911-Turbo-S F6 3.7 B 640 800 |Fishdih • 911 Turbo S
DE Porsche MY25-Boxster-S F4 2.5 T 350 420 |Fishdih • Boxster S
JP Subaru MY25-ASCENT-AWD F4 2.4 T 260 376 |Fishdih • ASCENT AWD
JP Lexus MY25-GX-550 V6 3.445 B 349 650 |Fishdih • GX 550
JP Lexus MY25-LC-500 V8 4.969 N 471 540 |Fishdih • LC 500
JP Toyota MY25-GR-COROLLA 3 1.618 T 300 400 |Fishdih • GR COROLLA
DE Audi MY25-RS-5-Sportback V6 2.9 B 444 600 |Fishdih • RS 5 Sportback
DE Audi MY25-RS3 5 2.5 T 394 500 |Fishdih • RS3
IT Lamborghini MY25-Revuelto V12 6.498 N 814 725 |Fishdih • Revuelto
DE Volkswagen MY25-Jetta 4 1.498 T 158 250 |Fishdih • Jetta
SE Volvo MY25-S60-B5 4 1.969 T 247 350 |Fishdih • S60 B5
]]
	for line in data:gmatch("[^\n]+") do
		local head, alias = line:match("^(.-)%s*|(.*)$")
		local w = (head or line):split(" ")
		local p = {
			w[2] .. " " .. w[3],
			tonumber(w[4]:match("%d+")),
			tonumber(w[5]),
			w[4]:match("%a") or "Inline",
			({ T = "Turbo", B = "Twin-Turbo", S = "Supercharged", C = "Twin-Charged" })[w[6]] or false,
			tonumber(w[7]),
			tonumber(w[8]),
			country = w[1],
			make = w[2],
			code = w[3],
			alias = alias, fish = alias and alias:find("Fishdih",1,true)~=nil,
			fuel = w[9] or "Petrol",
		}
		table.insert(profiles, p)
	end
	-- Approximate system kW, Nm, motor count and battery kWh (not necessarily usable).
	-- Iranian prototype variants: https://bama.ir/news/16002/ikco-tara-ev and https://bama.ir/news/21141/
	-- Ioniq boost rating: https://www.hyundai.com/id/en/find-a-car/ioniq5n/specification
	local electric = [[
US Tesla 760 1420 3 95 Model S Plaid
US Tesla 380 660 2 75 Model 3 Performance
US Tesla 500 850 2 95 Model X
US Tesla 330 590 2 75 Model Y
US Tesla 630 1000 3 123 Cybertruck Beast
US Rivian 623 1231 4 135 R1T
US Rivian 533 1124 2 131 R1S
IR IKCO 120 300 1 52 Rira Electric
IR IKCO 100 200 1 45 Tara Electric A
IR IKCO 120 300 1 45 Tara Electric B
IR Saipa 70 160 1 28 Saina EV concept
DE Porsche 560 1050 2 84 Taycan Turbo S
DE Audi 475 830 2 84 RS e-tron GT
US Lucid 828 1390 2 118 Air Dream Performance
HR Rimac 1408 2360 4 120 Nevera
JP Nissan 110 320 1 40 Leaf
KR Hyundai 478 770 2 84 Ioniq 5 N (N Grin Boost)
KR Kia 430 740 2 77 EV6 GT
CN BYD 390 670 2 82 Seal AWD
CN BYD 150 310 1 60 Atto 3
]]
	for line in electric:gmatch("[^\n]+") do
		local w = line:split(" ")
		local kw = tonumber(w[3])
		local model = table.concat(w, " ", 7)
		table.insert(profiles, {
			w[2] .. " " .. model,
			0,
			0,
			"EV",
			false,
			math.round(kw / 0.7457),
			tonumber(w[4]),
			country = w[1],
			make = w[2],
			code = model,
			fuel = "EV",
			kw = kw,
			motors = tonumber(w[5]),
			battery = tonumber(w[6]),
		})
	end
	local namesFa = {
		Paykan = "پیکان",
		Samand = "سمند",
		Soren = "سورن",
		Dena = "دنا",
		Rira = "ریرا ری را",
		Tara = "تارا",
		Pride = "پراید",
		Tiba = "تیبا",
		Saina = "ساینا",
		Quick = "کوییک",
		Atlas = "اطلس",
		Sahand = "سهند",
		Shahin = "شاهین",
		Aria = "آریا",
		Sepand = "سپند",
		Junior = "نیسان آبی",
		Patrol = "پاترول",
		Roniz = "رونیز",
		B2000 = "وانت مزدا",
		Pajero = "پاجرو",
		Persia = "پرشیا پارس",
		Megane = "مگان",
		L90 = "تندر ال نود",
		Sahra = "صحرا",
		Simorgh = "سیمرغ",
		Ahoo = "آهو",
		Shahbaz = "شهباز",
		Peugeot = "پژو",
		Saipa = "سایپا",
		IKCO = "ایران خودرو",
		EV = "برقی",
		Electric = "برقی",
		Chevrolet = "شورولت",
		Cadillac = "کادیلاک",
		Buick = "بیوک",
		Renault = "رنو",
		Zamyad = "زامیاد",
		Tesla = "تسلا",
	}
	for _, p in ipairs(profiles) do
		local index = p[1] .. " " .. (p.alias or "") .. " " .. p.fuel
		p.keywords = ""
		for word, translated in pairs(namesFa) do
			if index:find(word, 1, true) then
				p.keywords ..= " " .. translated
			end
		end
		if not table.find(DB.countries, p.country) then
			table.insert(DB.countries, p.country)
		end
		if not table.find(DB.makes, p.make) then
			table.insert(DB.makes, p.make)
		end
	end
	table.sort(DB.makes)
	table.sort(DB.countries)
end

local byName = {}
for _, p in ipairs(profiles) do
	byName[p[1]] = p
end

local ecus = { "Custom", "DRAG ECU", "SPORT ECU", "SLAMMED ECU", "LUXE ECU", "PERFORMANCE ECU" }
local maps = { {}, { 7500, 4500 }, { 7000, 3200 }, { 6200, 2200 }, { 6000, 1800 }, { 7800, 3900 } }
local radiators = {
	"Toyota",
	"Honda",
	"Caterpillar",
	"Perkins",
	"Kia",
	"Hyundai",
	"Komatsu",
	"Volvo",
	"Mitsubishi",
	"Denso",
}
local coolers = {
	"Mishimoto",
	"SpeedFactory",
	"Plazmaman",
	"Treadstone",
	"Powerhouse Racing",
	"HKS",
	"Garret",
	"Wager Tuning",
	"MAHLE",
	"Valeo",
}
local intakes = {
	"K&N",
	"aFe Power",
	"Injen",
	"AEM",
	"S&B Filters",
	"Mishimoto",
	"BMC",
	"JLT Performance",
	"DEMON_TuNIN",
}
local exhausts = {
	"Borla Exhaust",
	"Magnaflow",
	"Flowmaster",
	"AWE",
	"Valvetronic Designs",
	"Daytona",
	"MBRP",
	"GT",
	"Balochi",
	"Soren Turboei",
	"RANGEROVERI",
}
local brakeBrands = {
	Stock = { "Factory" },
	OEM = { "Toyota Genuine", "Honda Genuine", "Motorcraft" },
	Aftermarket = { "Brembo", "Wilwood", "AP Racing" },
}
-- Illustrative deceleration targets in g, not manufacturer test data.
local brakeG = {
	Factory = 0.82,
	["Toyota Genuine"] = 0.90,
	["Honda Genuine"] = 0.90,
	Motorcraft = 0.92,
	Brembo = 1.15,
	Wilwood = 1.18,
	["AP Racing"] = 1.22,
}
local function axleKey(group, attachment, s)
	if group.Name == "WheelFL" or group.Name == "WheelFR" then
		return "FrontDrop"
	end
	if group.Name == "WheelBL" or group.Name == "WheelBR" then
		return "RearDrop"
	end
	return attachment and s.CFrame:PointToObjectSpace(attachment.WorldPosition).Z < 0 and "FrontDrop"
		or "RearDrop"
end
local turboTypes = {
	Sequential = true,
	["Centrifugal Turbo"] = true,
	Turbo = true,
	["Quad-Turbo"] = true,
	["Twin-Turbo"] = true,
	["Twin-Charged"] = true,
}
local function pressure()
	if turboTypes[tune.Aspiration] then
		return tune.Turbo == "On" and math.min(tune.BoostPSI, tune.Wastegate) or 0
	end
	return (tune.Aspiration == "Supercharged" or tune.Aspiration == "Pro Charged") and 6 or 0
end
local function aspirationChanged()
	set("Turbo", turboTypes[tune.Aspiration] and "On" or "Off")
	if turboTypes[tune.Aspiration] and tune.BoostPSI == 0 then
		set("BoostPSI", 8)
	end
end
