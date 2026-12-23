# Synthetic copyright evidence only; generated pixels are CC0. Windows font
# binaries are not redistributed. Run from the repository root.
Add-Type -AssemblyName System.Drawing
$ocrOutput = Join-Path $PSScriptRoot '../test/fixtures/publication_ocr'
$ocrOutput = [System.IO.Path]::GetFullPath($ocrOutput)
[System.IO.Directory]::CreateDirectory($ocrOutput) | Out-Null
foreach ($ocrSample in @(
    @{ Name='chinese'; Text='初版发行 2024年6月15日'; Font='Microsoft YaHei' },
    @{ Name='japanese'; Text='初版発行 2023年8月12日'; Font='Yu Gothic' },
    @{ Name='reprint'; Text="初版発行 2023年8月12日`n再版発行 2024年6月15日"; Font='Yu Gothic' }
)) {
    $ocrBitmap = [System.Drawing.Bitmap]::new(1100, 220)
    $ocrGraphics = [System.Drawing.Graphics]::FromImage($ocrBitmap)
    $ocrGraphics.Clear([System.Drawing.Color]::White)
    $ocrGraphics.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $ocrFont = [System.Drawing.Font]::new($ocrSample.Font, 30, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $ocrGraphics.DrawString($ocrSample.Text, $ocrFont, [System.Drawing.Brushes]::Black, 25, 35)
    $ocrBitmap.Save((Join-Path $ocrOutput ($ocrSample.Name+'.png')), [System.Drawing.Imaging.ImageFormat]::Png)
    if ($ocrSample.Name -eq 'japanese') {
        $ocrBitmap.RotateFlip([System.Drawing.RotateFlipType]::Rotate90FlipNone)
        $ocrBitmap.Save((Join-Path $ocrOutput 'rotated.png'), [System.Drawing.Imaging.ImageFormat]::Png)
    }
    $ocrFont.Dispose(); $ocrGraphics.Dispose(); $ocrBitmap.Dispose()
}
$ocrBitmap = [System.Drawing.Bitmap]::new(320, 1000)
$ocrGraphics = [System.Drawing.Graphics]::FromImage($ocrBitmap)
$ocrGraphics.Clear([System.Drawing.Color]::White)
$ocrGraphics.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
$ocrFont = [System.Drawing.Font]::new('Yu Gothic', 32, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
$ocrY = 25
foreach ($ocrChar in '初版発行二〇二三年八月十二日'.ToCharArray()) {
    $ocrGraphics.DrawString([string]$ocrChar, $ocrFont, [System.Drawing.Brushes]::Black, 120, $ocrY)
    $ocrY += 42
}
$ocrBitmap.Save((Join-Path $ocrOutput 'vertical.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$ocrFont.Dispose(); $ocrGraphics.Dispose(); $ocrBitmap.Dispose()
