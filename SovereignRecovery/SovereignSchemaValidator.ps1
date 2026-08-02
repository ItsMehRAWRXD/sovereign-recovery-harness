#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Schema Validator - JSON and hashtable structure validation.
.DESCRIPTION
    Validates objects against declarative schemas with type checking,
    required fields, regex patterns, and custom validators.
#>
param()

function Test-Schema([object]$data,[hashtable]$schema,[string]$path='') {
    $errors = [System.Collections.Generic.List[string]]::new()
    if ($schema.type) {
        $actual = $data.GetType().Name
        $expected = $schema.type
        if ($expected -eq 'string' -and $data -isnot [string]) { $errors.Add("$path expected string, got $actual") }
        if ($expected -eq 'int' -and $data -isnot [int] -and $data -isnot [long]) { $errors.Add("$path expected int, got $actual") }
        if ($expected -eq 'bool' -and $data -isnot [bool]) { $errors.Add("$path expected bool, got $actual") }
        if ($expected -eq 'array' -and $data -isnot [array] -and $data -isnot [System.Collections.IList]) { $errors.Add("$path expected array, got $actual") }
        if ($expected -eq 'object' -and $data -isnot [hashtable] -and $data -isnot [System.Collections.IDictionary] -and $data -isnot [PSCustomObject]) { $errors.Add("$path expected object, got $actual") }
    }
    if ($schema.required -and $data -is [hashtable]) {
        foreach ($k in $schema.required) {
            if (-not $data.ContainsKey($k)) { $errors.Add("$path missing required field '$k'") }
        }
    }
    if ($schema.pattern -and $data -is [string]) {
        if ($data -notmatch $schema.pattern) { $errors.Add("$path does not match pattern '$($schema.pattern)'") }
    }
    if ($schema.minLength -and $data.Length -lt $schema.minLength) { $errors.Add("$path length $([string]$data.Length) < min $($schema.minLength)") }
    if ($schema.maxLength -and $data.Length -gt $schema.maxLength) { $errors.Add("$path length $([string]$data.Length) > max $($schema.maxLength)") }
    if ($schema.enum -and ($data -notin $schema.enum)) { $errors.Add("$path value '$data' not in enum") }
    if ($schema.properties -and ($data -is [hashtable] -or $data -is [PSCustomObject])) {
        foreach ($k in $schema.properties.Keys) {
            $val = if ($data -is [hashtable]) { $data[$k] } else { $data.$k }
            if ($null -ne $val) {
                $sub = Test-Schema $val $schema.properties[$k] "$path.$k"
                $errors.AddRange($sub)
            }
        }
    }
    if ($schema.items -and ($data -is [array] -or $data -is [System.Collections.IList])) {
        for ($i=0; $i -lt $data.Count; $i++) {
            $sub = Test-Schema $data[$i] $schema.items "$path[$i]"
            $errors.AddRange($sub)
        }
    }
    if ($schema.validator -and $data) {
        try {
            $ok = & $schema.validator $data
            if (-not $ok) { $errors.Add("$path custom validator failed") }
        } catch {
            $errors.Add("$path validator error: $($_.Exception.Message)")
        }
    }
    return $errors
}
function Assert-Schema([object]$data,[hashtable]$schema) {
    $errs = Test-Schema $data $schema
    if ($errs.Count -gt 0) {
        throw "Schema validation failed:`n" + ($errs -join "`n")
    }
}

Export-ModuleMember -Function Test-Schema,Assert-Schema
