.PHONY: age-init sm-upload sm-download sm-delete gcs-init-bucket gcs-grant upload download
#--------------------------------------------------
age-init:
	@mise run age:init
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
gcs-grant:
	@mise run gcs:grant_access
#--------------------------------------------------
upload:
	@mise run test-settings:upload
download:
	@mise run test-settings:download
