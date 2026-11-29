# Quiosque de Copacabana — MVP Fase 1

Jogo mobile (Android) de administração de quiosque de praia. Godot 4.7, GDScript, renderer Compatibility, viewport 1080x1920.

## Como rodar
1. Abra `project.godot` no Godot 4.7+.
2. Rode a cena principal `scenes/Main.tscn`.

## Build Android
- Instale Android SDK + export templates do Godot.
- Project > Export > Android (debug) → APK/AAB.

## Supabase
Configure `SUPABASE_URL` e `SUPABASE_ANON` em `scripts/autoload/SupabaseClient.gd` (ou env). Crie tabela `profiles` com RLS.

## Testes
GUT em `tests/`. Antes de rodar, importe o projeto:
```
godot --headless --import
```
Depois:
```
godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -ginclude_subdirs -gexit
```

## Limitações conhecidas
- Sem assets finais (placeholders).
- iOS não incluído.
- Amizades/ranking/IAP fora do escopo.
- Supabase requer credenciais externas.
