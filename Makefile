.PHONY: lint age-init age-rotate sm-upload sm-download sm-delete gcs-init-bucket gcs-grant upload download
lint:
	@mise run lint
#--------------------------------------------------
age-init:
	@mise run age:init
age-rotate:
	@mise run age:rotate
#--------------------------------------------------
sm-upload:
	@mise run secret-manager:upload
sm-download:
	@mise run secret-manager:download
sm-delete:
	@mise run secret-manager:delete
#--------------------------------------------------
gcs-init-bucket:
	@mise run gcs:init_bucket
#--------------------------------------------------
resolve_gcs_uri:
	@mise run test-settings:resolve_gcs_uri
upload:
	@mise run test-settings:upload .env
download:
	@mise run test-settings:download
delete:
	@mise run test-settings:delete
