$here = $PSScriptRoot
$files = Get-ChildItem -Path $here -Filter '*.ps1' -File
foreach ($file in $files) {
    . $file.FullName
}
Export-ModuleMember -Function * -Alias * -Variable *
