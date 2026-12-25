# ============================================================
#  静态自检脚本：无需连接手机即可验证脚本编码、语法与包清单完整性
#  用法：.\test-lists.ps1
# ============================================================

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$failures = New-Object 'System.Collections.Generic.List[string]'

Write-Host "=== ColorOS ADB 精简工具包静态自检 ===" -ForegroundColor Cyan

# 1. 检查所有 .ps1 文件的 UTF-8 BOM 与语法
$psFiles = Get-ChildItem $Root -Filter '*.ps1' | Sort-Object Name
foreach ($f in $psFiles) {
    $bytes = [System.IO.File]::ReadAllBytes($f.FullName)
    $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
    if (-not $hasBom) {
        $failures.Add("[$($f.Name)] 缺少 UTF-8 BOM（Windows PowerShell 5.1 读取中文可能报错）")
    }
    $parseErrors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$parseErrors)
    if ($parseErrors.Count -gt 0) {
        foreach ($e in $parseErrors) {
            $failures.Add("[$($f.Name)] 语法错误 L$($e.Extent.StartLineNumber): $($e.Message)")
        }
    } else {
        Write-Host ("  [OK] {0,-26} BOM={1,-5} Syntax=OK" -f $f.Name, $hasBom) -ForegroundColor Green
    }
}

# 2. 解析 clean-coloros16.ps1 中的批清单与红线清单
$cleanPath = Join-Path $Root 'clean-coloros16.ps1'
$cleanAst = [System.Management.Automation.Language.Parser]::ParseFile($cleanPath, [ref]$null, [ref]$null)
$targetVars = @('Batch1', 'Batch2A', 'Batch2B', 'Batch3', 'Batch4', 'Batch5', 'NeverTouch')
$lists = @{}
$cleanAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true) | ForEach-Object {
    $name = $_.Left.VariablePath.UserPath
    if ($name -in $targetVars) {
        $items = @($_.Right.FindAll({ param($s) $s -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object { $_.Value })
        $lists[$name] = $items
    }
}

foreach ($v in $targetVars) {
    if (-not $lists.ContainsKey($v) -or $lists[$v].Count -eq 0) {
        $failures.Add("未找到清单变量 `$$v 或列表为空")
    }
}

# 3. 检查批间/批内重复、红线交集、包名合法性
$allEntries = @()
foreach ($b in @('Batch1', 'Batch2A', 'Batch2B', 'Batch3', 'Batch4', 'Batch5')) {
    if (-not $lists.ContainsKey($b)) { continue }
    Write-Host ("  清单 {0,-8}: {1,2} 个" -f $b, $lists[$b].Count) -ForegroundColor Gray
    foreach ($pkg in $lists[$b]) {
        if ($pkg -notmatch '^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z0-9_]+)+$') {
            $failures.Add("[$b] 包名格式异常: '$pkg'")
        }
        foreach ($nt in $lists['NeverTouch']) {
            if ($pkg -like $nt) {
                $failures.Add("[$b] 包 '$pkg' 命中红线规则 '$nt'")
            }
        }
        $allEntries += [PSCustomObject]@{ Batch = $b; Pkg = $pkg }
    }
}

$dups = $allEntries | Group-Object Pkg | Where-Object { $_.Count -gt 1 }
foreach ($d in $dups) {
    $where = ($d.Group | ForEach-Object { $_.Batch }) -join ', '
    $failures.Add("发现重复包名 '$($d.Name)' 位于: $where")
}

Write-Host ("  红线 NeverTouch: {0,2} 条规则" -f $lists['NeverTouch'].Count) -ForegroundColor Gray

# 4. 检查 .bat 启动器是否存在且为纯 ASCII
foreach ($bat in @('精简-启动.bat', '回滚-启动.bat', '补冻与巡检-启动.bat')) {
    $bp = Join-Path $Root $bat
    if (-not (Test-Path $bp)) {
        $failures.Add("缺少启动器文件: $bat")
    } else {
        $rawBytes = [System.IO.File]::ReadAllBytes($bp)
        $nonAscii = @($rawBytes | Where-Object { $_ -gt 127 })
        if ($nonAscii.Count -gt 0) {
            $failures.Add("[$bat] 包含非 ASCII 字符，可能导致中文 Windows 代码页异常")
        } else {
            Write-Host ("  [OK] {0,-26} PureASCII=True" -f $bat) -ForegroundColor Green
        }
    }
}

if ($failures.Count -gt 0) {
    Write-Host "`n[FAIL] 自检未通过（共 $($failures.Count) 项问题）：" -ForegroundColor Red
    foreach ($msg in $failures) { Write-Host "  - $msg" -ForegroundColor Red }
    exit 1
}

Write-Host "`n[PASS] 全部静态自检通过！（总计 $($allEntries.Count) 个去重包，红线零交集）" -ForegroundColor Green
exit 0
