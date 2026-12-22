# Local models

No model weights live in git (`*.gguf` is gitignored). Put a `.gguf` file
here only for local development; it is extracted to the app documents
directory at load time when configured as `assets/models/<name>.gguf`.

Default on-device model (downloaded/cached by llamadart on first load —
needs network once, then runs fully offline):

```
hf://unsloth/SmolLM2-135M-Instruct-GGUF/SmolLM2-135M-Instruct-Q2_K.gguf
```

Configure it in **Settings → AI Engine → Local (on-device) → Model source**,
then tap **Load model**. Larger curated models are Plan 3 work
(`docs/superpowers/plans/2026-11-25-capability-and-models.md`).
