Reserved for runtime singletons added in Phase 9+ (GameManager, SaveManager,
AudioManager). GameConfig lives in scripts/systems/ instead: it is a class_name,
not an autoload, so its constants can be used as @export defaults.
