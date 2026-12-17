$ErrorActionPreference='Stop'
foreach($a in 'LeonA','ClaireB','LeonA-NoHD','ClaireB-NoHD','Common'){
 $rows=@(Import-Csv "$PSScriptRoot\$a.csv")
 $seen=@{}
 foreach($r in $rows){
  if(!$r.Path -or $r.Path -match '(^[\\/]|:|\.\.)' -or $seen.ContainsKey($r.Path) -or $r.Hash -notmatch '^[0-9a-f]{64}$'){throw "$a invalid row $($r.Path)"}
  $seen[$r.Path]=$true
  if($a -ne 'Common'){
   if(!$r.Path.StartsWith('natives\stm\') -or !$r.File.StartsWith('D:\RPD-Replay-4090\Source\') -or $r.File.Contains('..')){throw $r.Path}
   if($r.Mod -notin @('HD',($a -split '-')[0],($a -replace '[AB](-NoHD)?$','Patch'))){throw $r.Mod}
  }
 }
 if(!$rows.Count){throw $a}
 if($a -like '*-NoHD'){
  $base=Import-Csv "$PSScriptRoot\$($a.Split('-')[0]).csv" | Where-Object Mod -ne HD
  if(Compare-Object $base $rows -Property Mod,Path,Hash,File){throw $a}
 }
 "$a OK $($rows.Count)"
}
