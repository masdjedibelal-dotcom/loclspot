# dale-Logo-Dateien

Icon und Schriftzug „¡dale“ (weiches umgedrehtes Ausrufezeichen, Beere #C8466E), gewählt am 15.12.2026.

```
node tool/brand_icons/make.mjs
python3 -c "from PIL import Image; import glob; [Image.open(f).convert('RGB').save(f) for f in glob.glob('ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png')+['web/public/img/apple-touch-icon.png','web/public/img/favicon.png']]"
```

Schreibt iOS-App-Icons, Startbild, Zeichen (PNG/SVG) für App und Website, Favicon, Apple-Touch-Icon und das Admin-Favicon. Der zweite Befehl entfernt den Alphakanal, den Apple beim App-Icon ablehnt. `og.png` enthält das Zeichen als Bild und wurde einmalig von Hand angepasst.
