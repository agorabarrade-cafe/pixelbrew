.PHONY: release

release:
	MIX_ENV=prod mix deps.get --only prod
	MIX_ENV=prod mix assets.vendor
	MIX_ENV=prod mix release --overwrite
