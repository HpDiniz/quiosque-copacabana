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

## Login Google + Supabase (Fase 2)
Modo default: local (save em arquivo). Para ativar remoto:
1. Preencha SUPABASE_URL/SUPABASE_ANON_KEY no SupabaseClient.gd (ou use as chaves do Vault).
2. Aplique supabase_migration.sql no projeto Supabase.
3. Chame SupabaseClient.set_session(access_token, refresh_token) apos o callback OAuth.
Pendente: deep-link Android (intent-filter no manifest) para callback OAuth; requer build customizado.
- Sem assets finais (placeholders).
- iOS não incluído.
- Amizades/ranking/IAP fora do escopo.
- Supabase requer credenciais externas.

## Fase 3 - Deploy
### Edge function
```
supabase functions deploy help_friend --project-ref <ref>
```
### Android deep-link
Custom template em `android_build/AndroidManifest.xml` com intent-filter scheme `com.openbot.quiosque` host `auth-callback`.
### Device test
```
bash scripts/device_test.sh
```
