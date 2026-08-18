# Giveria Academy Helper

Prosty helper dla klienta Giveria Academy OTS na Windows.

## Funkcje

- rotacyjny hotkey `.` co losowe 2000–2150 ms,
- health potion `,` przy 85% maksymalnego HP,
- wybór kolejnego celu `Space` co 10 sekund,
- Start/Pauza z okna aplikacji oraz klawiszem `F8`,
- zakończenie helpera klawiszem `F9` lub przyciskiem `Zatrzymaj`,
- wysyłanie klawiszy wyłącznie wtedy, gdy okno gry jest aktywne,
- brak zapisywania logów na dysku.

Helper nie zawiera cavebota, automatycznego chodzenia ani obsługi zabezpieczeń AntiBot.

## Uruchomienie

1. Uruchom klienta Giveria Academy i zaloguj postać.
2. Otwórz `GiveriaAcademyHelper.exe`.
3. Wpisz aktualne maksymalne HP i MP postaci. Bieżące wartości nie muszą być pełne.
4. Kliknij `Start`.

Pliki `GiveriaAcademyHelper.exe` oraz `GiveriaAcademyHelper.ps1` muszą znajdować się w tym samym folderze.

## Sterowanie

- `Start` / `Pauza` / `Wznów` — sterowanie z GUI,
- `F8` — start lub pauza,
- `F9` — zakończenie procesu helpera,
- `Zatrzymaj` — zakończenie z GUI.

## Wymagania

- Windows,
- Windows PowerShell 5.1,
- uruchomiony klient Giveria Academy (`client.exe`).

## Pliki źródłowe

- `GiveriaAcademyHelper.ps1` — odczyt statystyk i automatyzacja hotkeyów,
- `src/GiveriaHelperLauncher.cs` — kod minimalnego launchera GUI.
- `build.ps1` — lokalna kompilacja launchera GUI.

## Ważne

Używasz programu na własną odpowiedzialność. Przed użyciem upewnij się, że jego funkcje są zgodne z aktualnym regulaminem serwera.
