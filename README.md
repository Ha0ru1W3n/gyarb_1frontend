# GYARB frontend

Flutter-desktopgränssnitt för den lokala Go-backenden i `Gyarb_1`.

## Start

1. Installera Flutter SDK med macOS desktop-stöd.
2. Starta backend: `cd /Users/wen/GolandProjects/haorui/Gyarb_1 && go run ./cmd/server`
3. Kör `flutter pub get` och sedan `flutter run -d macos` i detta projekt.

Standard-URL är `http://localhost:8080`; ändra den och spara på Status-sidan.
API-nyckeln visas, lagras eller skickas aldrig av Flutter; den tillhör enbart Go-backenden.

## Studiemetod

Bygg studien, välj exakta modeller i varje System 1/2-konfiguration och välj **Torrkörning och granskning**. För att genomföra en betald körning krävs sedan den explicita dialogbekräftelsen. Exempelkorpusen från backend motsvarar de förifyllda pilotfallen; ersätt alltid pilotrubriken före verklig datainsamling.

Backendens CSV-export finns på `/v1/studies/{id}/export.csv`. Slutförda records sparas av backend i JSONL; avbrutna körningar återupptas inte automatiskt efter omstart.

## Begränsningar

Den första lokala versionen fokuserar på den säkra kärnarbetsgången. Avancerad korpus-JSON-import/export, fullt detaljerad tabellfiltrering och visuella diagram kan byggas ovanpå backendens råanalys som visas i Resultat.

codex resume 01a06919-729c-77b1-bc3c-997e667c5054