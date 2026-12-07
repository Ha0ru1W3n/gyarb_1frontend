# GYARB frontend

Flutter-desktopgränssnitt för den lokala Go-backenden i `Gyarb_1`.

## Start

1. Installera Flutter SDK med macOS desktop-stöd.
2. Starta backend: `cd /Users/wen/GolandProjects/haorui/Gyarb_1 && go run ./cmd/server`
3. Kör `flutter pub get` och sedan `flutter run -d macos` i detta projekt.

Backend-URL är fast satt till `http://localhost:8080`.
API-nyckeln visas, lagras eller skickas aldrig av Flutter; den tillhör enbart Go-backenden.

## Studiemetod

Gränssnittet har ett enda fast testpaket och inget fält för egna prompts. Ange
tre temperaturer mellan 0 och 2. GPT-4.1 får temperaturerna direkt och GPT-5.6
Sol får automatiskt närmaste ordnade reasoning-nivå enligt
`0=none`, `0.5=low`, `1=medium`, `1.5=high`, `2=xhigh`.

Varje modell kör två fasta uppgifter—baskonvertering och en variabel HTTP-
rate-limiter—tio gånger på varje nivå: 2 uppgifter × 2 modeller × 3 nivåer × 10
repetitioner = 120 API-anrop. Börja med **Validera 120-körningsplan**; den
använder inga tokens. En separat dialog krävs innan den
betalda körningen startar.

När alla 120 körningar är klara visas de tolv uppgifts-/inställningsgrupperna i
Resultat, med genomsnittlig poäng av 10, funktionspass, Jaccardlikhet, tokens och
latens. Backend räknar först på samtliga svar och behåller därefter bara ett
fullständigt kodsvar per uppgift och inställning. Alla 120 mät- och poängrader
finns kvar.

Backendens CSV-export finns på `/v1/studies/{id}/export.csv`. Slutförda records sparas av backend i JSONL; avbrutna körningar återupptas inte automatiskt efter omstart.

Temperatur och reasoning effort är olika API-kontroller. Mappningen ovan är en
uttalad ordinal kalibrering för experimentet, inte en officiell matematisk
ekvivalens.
