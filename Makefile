.PHONY: age-init age-upload age-download gcs-init-bucket gcs-grant upload download
#--------------------------------------------------
age-init:
	@mise run age:init
age-upload:
	@mise run age:upload
age-download:
	@mise run age:download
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
