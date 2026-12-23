set pagination off
set confirm off
set print frame-arguments scalars
target remote localhost:1235
break mmc_blk_mq_issue_rq
continue
backtrace 4
info threads 3
delete
detach
