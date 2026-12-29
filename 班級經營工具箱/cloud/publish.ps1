param([switch]$Production,[Parameter(Mandatory)][string]$ExpectedDeploy)
$ErrorActionPreference='Stop'
$siteId='4b6584bb-cb2f-4175-804e-027f62689751'
$base="https://api.netlify.com/api/v1/sites/$siteId"
$cfg=Get-Content -Raw "$env:APPDATA\netlify\Config\config.json"|ConvertFrom-Json
$auth=@{Authorization="Bearer "+$cfg.users.($cfg.userId).auth.token}
$site=Invoke-RestMethod -Headers $auth -Uri $base
if($site.deploy_id -ne $ExpectedDeploy -or $site.published_deploy.locked -or $site.ssl_url -ne 'https://student-grade-ledger-76def6fb.netlify.app'){throw '原站版本變動，請先核對'}
$files=@{}
foreach($file in (Invoke-RestMethod -Headers $auth -Uri "$base/files")){$files[$file.path]=$file.sha}
if($files.Count -ne 4 -or !$files['/index.html']){throw '請先核對原站檔案'}
$homePage=Join-Path $PSScriptRoot '..\班級經營工具箱_底部工作列寵物版.html'
$files['/index.html']=(Get-FileHash -Algorithm SHA1 $homePage).Hash.ToLower()
$work=Join-Path $env:TEMP ('toolbox-build-'+[guid]::NewGuid())
$null=New-Item -ItemType Directory -Path $work
$secret="$env:TEMP\toolbox-cloud-test-76def6fb.txt"
$bucket='toolbox-test-v1'
if($Production){
  $secret="$HOME\Downloads\班級工具箱私人配對碼.txt"
  $bucket='toolbox-private-v1'
}
if(!(Test-Path -LiteralPath $secret)){
  if($Production){throw '請先確認原配對碼位置，勿為既有雲端資料重建配對碼'}
  $chars='ABCDEFGHJKLMNPQRSTUVWXYZ23456789'
  $code=-join (1..26|ForEach-Object {$chars[[Security.Cryptography.RandomNumberGenerator]::GetInt32(32)]})
  [IO.File]::WriteAllText($secret,$code)
}
$env:NODE_PATH="$env:APPDATA\npm\node_modules\netlify-cli\node_modules"
node "$PSScriptRoot\bundle.cjs" $work $secret $bucket
if($LASTEXITCODE){throw '建置失敗'}
$zip="$work\class-sync.zip"
Compress-Archive -LiteralPath "$work\class-sync.js" -DestinationPath $zip
$fn=(Get-FileHash -Algorithm SHA256 $zip).Hash.ToLower()
$body=@{files=$files;functions=@{'class-sync'=$fn};draft=(!$Production);title='Encrypted classroom sync with revision checks'}|ConvertTo-Json -Depth 6
$deploy=Invoke-RestMethod -Method Post -Headers $auth -Uri "$base/deploys" -ContentType 'application/json' -Body $body
$endpoint='https://api.netlify.com/api/v1/deploys/'+$deploy.id
$deploy.id
if($deploy.required -contains $files['/index.html']){$null=Invoke-RestMethod -Method Put -Headers $auth -Uri "$endpoint/files/index.html" -ContentType 'application/octet-stream' -InFile (Resolve-Path $homePage).Path}
if($deploy.required_functions -contains $fn){$null=Invoke-RestMethod -Method Put -Headers $auth -Uri "$endpoint/functions/class-sync?runtime=js" -ContentType 'application/octet-stream' -InFile $zip}
for($i=0;$i -lt 20;$i++){ $state=Invoke-RestMethod -Headers $auth -Uri $endpoint; if($state.state -in 'ready','error'){break};Start-Sleep -Seconds 2}
$state|Select-Object id,deploy_ssl_url,state,published_at,error_message|ConvertTo-Json
