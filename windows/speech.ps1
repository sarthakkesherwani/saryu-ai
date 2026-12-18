param(
    [Parameter(Mandatory)][ValidateSet('listen', 'speak', 'apps')][string]$Mode,
    [string]$Language = 'en-US'
)
$ErrorActionPreference = 'Stop'
[Console]::InputEncoding = [System.Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)

if ($Mode -eq 'apps') {
    ConvertTo-Json -InputObject @(Get-StartApps | Select-Object Name, AppID) -Compress
    exit
}

Add-Type -AssemblyName System.Speech
if ($Mode -eq 'speak') {
    $speaker = [System.Speech.Synthesis.SpeechSynthesizer]::new()
    try { $speaker.Speak([Console]::In.ReadToEnd()) } finally { $speaker.Dispose() }
    exit
}

$culture = [Globalization.CultureInfo]::GetCultureInfo($Language)
$recognizers = [System.Speech.Recognition.SpeechRecognitionEngine]::InstalledRecognizers()
$recognizer = $recognizers | Where-Object { $_.Culture.Name -eq $culture.Name } | Select-Object -First 1
if (!$recognizer) {
    $recognizer = $recognizers | Where-Object { $_.Culture.TwoLetterISOLanguageName -eq $culture.TwoLetterISOLanguageName } | Select-Object -First 1
}
if (!$recognizer) { throw "Install a compatible speech recognizer in Windows language settings." }
$engine = [System.Speech.Recognition.SpeechRecognitionEngine]::new($recognizer)
try {
    $engine.SetInputToDefaultAudioDevice()
    $engine.LoadGrammar([System.Speech.Recognition.DictationGrammar]::new())
    $engine.EndSilenceTimeout = [TimeSpan]::FromMilliseconds(850)
    $result = $engine.Recognize([TimeSpan]::FromSeconds(15))
    if ($result) { [Console]::WriteLine($result.Text) }
} finally { $engine.Dispose() }
