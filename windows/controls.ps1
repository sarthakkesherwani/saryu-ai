$ErrorActionPreference = 'Stop'
[Console]::InputEncoding = [System.Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$request = ConvertFrom-Json -InputObject ([Console]::In.ReadToEnd())
$element = [System.Windows.Automation.AutomationElement]
$walker = [System.Windows.Automation.TreeWalker]::ControlViewWalker

function Get-Controls($window) {
    $queue = [Collections.Generic.Queue[object]]::new()
    $queue.Enqueue($window)
    $result = [Collections.Generic.List[object]]::new()
    $visited = 0
    while ($queue.Count -gt 0 -and $visited -lt 350 -and $result.Count -lt 60) {
        $node = $queue.Dequeue()
        $visited++
        $current = $node.Current
        if ($current.IsPassword) { continue }
        $pattern = $null
        if ($current.Name -and $current.IsEnabled -and !$current.IsOffscreen -and
            $node.TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern, [ref]$pattern)) {
            $result.Add(@{ name = $current.Name; id = ($node.GetRuntimeId() -join ','); pattern = $pattern })
        }
        $child = $walker.GetFirstChild($node)
        while ($child -and $queue.Count -lt 350) {
            $queue.Enqueue($child)
            $child = $walker.GetNextSibling($child)
        }
    }
    return $result.ToArray()
}

if ($request.action -eq 'inspect') {
    $windows = @(Get-Process | Where-Object { $_.MainWindowHandle -ne 0 })
    $exact = @($windows | Where-Object { $_.ProcessName -eq $request.app -or $_.MainWindowTitle -eq $request.app })
    $hits = if ($exact.Count) { $exact } else {
        @($windows | Where-Object { $_.MainWindowTitle.EndsWith([string]$request.app, [StringComparison]::OrdinalIgnoreCase) })
    }
    $hits = @($hits)
    if ($hits.Count -ne 1) { throw 'Open the app and give Orbit a unique window title or process name.' }
    $proc = $hits[0]
    $window = $element::FromHandle($proc.MainWindowHandle)
    $controls = @(Get-Controls $window | ForEach-Object { @{ name = $_.name; id = $_.id } })
    ConvertTo-Json -InputObject @{ hwnd = $proc.MainWindowHandle.ToInt64().ToString(); pid = $proc.Id; started = $proc.StartTime.ToUniversalTime().Ticks.ToString(); title = $proc.MainWindowTitle; controls = $controls } -Depth 4 -Compress
    exit
}

if ($request.action -eq 'invoke') {
    $proc = Get-Process -Id $request.pid
    if ($proc.MainWindowHandle.ToInt64().ToString() -ne $request.hwnd -or
        $proc.StartTime.ToUniversalTime().Ticks.ToString() -ne $request.started -or
        $proc.MainWindowTitle -ne $request.title) { throw 'The app or window changed.' }
    $window = $element::FromHandle($proc.MainWindowHandle)
    $hits = @(Get-Controls $window | Where-Object { $_.id -eq $request.id -and $_.name -ceq $request.name })
    if ($hits.Count -ne 1) { throw 'The control changed or is no longer enabled.' }
    $hits[0].pattern.Invoke()
    exit
}
throw 'Unsupported control action.'
