# VM object holder v3: proper semaphore initial counts
$mm = [System.IO.MemoryMappedFiles.MemoryMappedFile]::CreateOrOpen("IGEMEQUIP_VM_SHAREDMEM", 0x10000)
$av = $mm.CreateViewAccessor()
$av.Write(0, [int]0)    # read ptr
$av.Write(4, [int]0)    # write ptr
$av.Flush(); $av.Dispose()
$sw = New-Object System.Threading.Semaphore(100, 100, "IGEMEQUIP_VM_SEM_WRITE")   # 100 free slots
$sr = New-Object System.Threading.Semaphore(0, 100,   "IGEMEQUIP_VM_SEM_READ")    # 0 records
$sl = New-Object System.Threading.Semaphore(1, 1,     "IGEMEQUIP_VM_SEM_LOCK")    # lock free
Write-Output ("holder v3 ready pid=" + $PID + "  WRITE=100 READ=0 LOCK=1")
Start-Sleep -Seconds 7200
