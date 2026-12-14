# The files index.json lists, one path per line (without index.json itself).
(.keys[]?.path),
(.publishers[]?.path),
(.products[]? | (.releases[]?.path), (.advisories[]?.path))
