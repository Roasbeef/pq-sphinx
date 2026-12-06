# Benchmark run after the ML-KEM sets moved to the lattice code, 2026-12-05

Output of `taskset -c 0-15 go test -run xxx -bench . -count 5 ./...` on the
same host as `2026-12-05-benchmarks.md` (13th Gen Intel Core i9-13900K,
Linux, linux/amd64, Go 1.27.3), later the same day, on the working tree in
which `MLKEM512`, `MLKEM768` and `MLKEM1024` are `latticeScheme` values and
circl is used only by the tests. Kept verbatim. lightning-onion was not
measured again.

```text
ok  	github.com/roasbeef/pq-sphinx	0.231s
?   	github.com/roasbeef/pq-sphinx/cmd/onionsize	[no test files]
ok  	github.com/roasbeef/pq-sphinx/kem	1.197s
goos: linux
goarch: amd64
pkg: github.com/roasbeef/pq-sphinx
cpu: 13th Gen Intel(R) Core(TM) i9-13900K
BenchmarkNewPacket/ML-KEM-512-16         	    2246	    523549 ns/op	  232305 B/op	     235 allocs/op
BenchmarkNewPacket/ML-KEM-512-16         	    2270	    519262 ns/op	  232299 B/op	     235 allocs/op
BenchmarkNewPacket/ML-KEM-512-16         	    2287	    517034 ns/op	  232297 B/op	     235 allocs/op
BenchmarkNewPacket/ML-KEM-512-16         	    2354	    515130 ns/op	  232297 B/op	     235 allocs/op
BenchmarkNewPacket/ML-KEM-512-16         	    2354	    518303 ns/op	  232298 B/op	     235 allocs/op
BenchmarkNewPacket/ML-KEM-768-16         	    1675	    721508 ns/op	  308330 B/op	     245 allocs/op
BenchmarkNewPacket/ML-KEM-768-16         	    1646	    733387 ns/op	  308330 B/op	     245 allocs/op
BenchmarkNewPacket/ML-KEM-768-16         	    1656	    730931 ns/op	  308330 B/op	     245 allocs/op
BenchmarkNewPacket/ML-KEM-768-16         	    1638	    734308 ns/op	  308330 B/op	     245 allocs/op
BenchmarkNewPacket/ML-KEM-768-16         	    1652	    730686 ns/op	  308330 B/op	     245 allocs/op
BenchmarkNewPacket/ML-KEM-1024-16        	    1156	   1018390 ns/op	  441195 B/op	     255 allocs/op
BenchmarkNewPacket/ML-KEM-1024-16        	    1176	   1021343 ns/op	  441195 B/op	     255 allocs/op
BenchmarkNewPacket/ML-KEM-1024-16        	    1159	   1029551 ns/op	  441194 B/op	     255 allocs/op
BenchmarkNewPacket/ML-KEM-1024-16        	    1064	   1050785 ns/op	  441195 B/op	     255 allocs/op
BenchmarkNewPacket/ML-KEM-1024-16        	    1171	   1023429 ns/op	  441195 B/op	     255 allocs/op
BenchmarkNewPacket/Kaiburr-1792-16       	     549	   2159223 ns/op	  787692 B/op	     285 allocs/op
BenchmarkNewPacket/Kaiburr-1792-16       	     506	   2203757 ns/op	  787691 B/op	     285 allocs/op
BenchmarkNewPacket/Kaiburr-1792-16       	     556	   2187796 ns/op	  787693 B/op	     285 allocs/op
BenchmarkNewPacket/Kaiburr-1792-16       	     517	   2192179 ns/op	  787693 B/op	     285 allocs/op
BenchmarkNewPacket/Kaiburr-1792-16       	     556	   2159136 ns/op	  787694 B/op	     285 allocs/op
BenchmarkNewPacket/Kaiburr-4608-16       	     206	   5765119 ns/op	  909870 B/op	     395 allocs/op
BenchmarkNewPacket/Kaiburr-4608-16       	     207	   5777932 ns/op	  909869 B/op	     395 allocs/op
BenchmarkNewPacket/Kaiburr-4608-16       	     207	   5783368 ns/op	  909870 B/op	     395 allocs/op
BenchmarkNewPacket/Kaiburr-4608-16       	     207	   5767481 ns/op	  909870 B/op	     395 allocs/op
BenchmarkNewPacket/Kaiburr-4608-16       	     207	   5751138 ns/op	  909870 B/op	     395 allocs/op
BenchmarkNewPacket/Kaiburr-6144-16       	     133	   9161746 ns/op	  920940 B/op	     454 allocs/op
BenchmarkNewPacket/Kaiburr-6144-16       	     133	   9038221 ns/op	  920944 B/op	     454 allocs/op
BenchmarkNewPacket/Kaiburr-6144-16       	     132	   9007485 ns/op	  920944 B/op	     454 allocs/op
BenchmarkNewPacket/Kaiburr-6144-16       	     133	   8990800 ns/op	  920941 B/op	     454 allocs/op
BenchmarkNewPacket/Kaiburr-6144-16       	     133	   9107589 ns/op	  920940 B/op	     454 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1-16    	    1410	    830456 ns/op	   51336 B/op	     205 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1-16    	    1456	    828189 ns/op	   51336 B/op	     205 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1-16    	    1449	    826195 ns/op	   51336 B/op	     205 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1-16    	    1436	    825292 ns/op	   51336 B/op	     205 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1-16    	    1446	    826071 ns/op	   51336 B/op	     205 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1-16    	    1956	    608292 ns/op	   57560 B/op	     195 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1-16    	    1938	    609642 ns/op	   57560 B/op	     195 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1-16    	    1950	    606948 ns/op	   57560 B/op	     195 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1-16    	    1964	    607473 ns/op	   57560 B/op	     195 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1-16    	    1948	    627726 ns/op	   57560 B/op	     195 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1+ML-KEM-768-16         	     787	   1502460 ns/op	  332921 B/op	     390 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1+ML-KEM-768-16         	     792	   1505408 ns/op	  332921 B/op	     390 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1+ML-KEM-768-16         	     790	   1513890 ns/op	  332921 B/op	     390 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1+ML-KEM-768-16         	     802	   1496789 ns/op	  332920 B/op	     390 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1+ML-KEM-768-16         	     798	   1499782 ns/op	  332921 B/op	     390 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-768-16         	     931	   1285017 ns/op	  332442 B/op	     380 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-768-16         	     945	   1277383 ns/op	  332441 B/op	     380 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-768-16         	     931	   1269575 ns/op	  332441 B/op	     380 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-768-16         	     954	   1267981 ns/op	  332441 B/op	     380 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-768-16         	     945	   1290483 ns/op	  332441 B/op	     380 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-1024-16        	     753	   1598189 ns/op	  506906 B/op	     390 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-1024-16        	     742	   1600125 ns/op	  506905 B/op	     390 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-1024-16        	     752	   1597395 ns/op	  506905 B/op	     390 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-1024-16        	     754	   1629668 ns/op	  506905 B/op	     390 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-1024-16        	     753	   1614287 ns/op	  506905 B/op	     390 allocs/op
BenchmarkProcess/ML-KEM-512-16                           	   13772	     86799 ns/op	 207.76 MB/s	   63840 B/op	      53 allocs/op
BenchmarkProcess/ML-KEM-512-16                           	   13956	     86545 ns/op	 208.36 MB/s	   63840 B/op	      53 allocs/op
BenchmarkProcess/ML-KEM-512-16                           	   13816	     86639 ns/op	 208.14 MB/s	   63840 B/op	      53 allocs/op
BenchmarkProcess/ML-KEM-512-16                           	   13824	     86531 ns/op	 208.40 MB/s	   63840 B/op	      53 allocs/op
BenchmarkProcess/ML-KEM-512-16                           	   13683	     87324 ns/op	 206.51 MB/s	   63840 B/op	      53 allocs/op
BenchmarkProcess/ML-KEM-768-16                           	    9802	    123788 ns/op	 197.38 MB/s	   84576 B/op	      55 allocs/op
BenchmarkProcess/ML-KEM-768-16                           	    9786	    131562 ns/op	 185.72 MB/s	   84576 B/op	      55 allocs/op
BenchmarkProcess/ML-KEM-768-16                           	    9464	    131399 ns/op	 185.94 MB/s	   84576 B/op	      55 allocs/op
BenchmarkProcess/ML-KEM-768-16                           	    9724	    128126 ns/op	 190.70 MB/s	   84576 B/op	      55 allocs/op
BenchmarkProcess/ML-KEM-768-16                           	    9920	    129734 ns/op	 188.33 MB/s	   84576 B/op	      55 allocs/op
BenchmarkProcess/ML-KEM-1024-16                          	    6900	    190548 ns/op	 178.61 MB/s	  112352 B/op	      57 allocs/op
BenchmarkProcess/ML-KEM-1024-16                          	    5853	    180839 ns/op	 188.20 MB/s	  112352 B/op	      57 allocs/op
BenchmarkProcess/ML-KEM-1024-16                          	    6190	    181358 ns/op	 187.66 MB/s	  112352 B/op	      57 allocs/op
BenchmarkProcess/ML-KEM-1024-16                          	    6210	    177248 ns/op	 192.01 MB/s	  112352 B/op	      57 allocs/op
BenchmarkProcess/ML-KEM-1024-16                          	    7272	    167189 ns/op	 203.56 MB/s	  112352 B/op	      57 allocs/op
BenchmarkProcess/Kaiburr-1792-16                         	    3481	    344695 ns/op	 186.00 MB/s	  219360 B/op	      63 allocs/op
BenchmarkProcess/Kaiburr-1792-16                         	    3429	    348611 ns/op	 183.91 MB/s	  219360 B/op	      63 allocs/op
BenchmarkProcess/Kaiburr-1792-16                         	    3458	    365758 ns/op	 175.29 MB/s	  219360 B/op	      63 allocs/op
BenchmarkProcess/Kaiburr-1792-16                         	    3494	    347883 ns/op	 184.29 MB/s	  219360 B/op	      63 allocs/op
BenchmarkProcess/Kaiburr-1792-16                         	    3465	    343746 ns/op	 186.51 MB/s	  219360 B/op	      63 allocs/op
BenchmarkProcess/Kaiburr-4608-16                         	    1046	   1135730 ns/op	  52.35 MB/s	  226080 B/op	      85 allocs/op
BenchmarkProcess/Kaiburr-4608-16                         	    1046	   1136968 ns/op	  52.29 MB/s	  226080 B/op	      85 allocs/op
BenchmarkProcess/Kaiburr-4608-16                         	    1050	   1130951 ns/op	  52.57 MB/s	  226081 B/op	      85 allocs/op
BenchmarkProcess/Kaiburr-4608-16                         	    1058	   1133377 ns/op	  52.46 MB/s	  226080 B/op	      85 allocs/op
BenchmarkProcess/Kaiburr-4608-16                         	    1059	   1129930 ns/op	  52.62 MB/s	  226080 B/op	      85 allocs/op
BenchmarkProcess/Kaiburr-6144-16                         	     654	   1813340 ns/op	  32.22 MB/s	  217184 B/op	      97 allocs/op
BenchmarkProcess/Kaiburr-6144-16                         	     658	   1835974 ns/op	  31.82 MB/s	  217184 B/op	      97 allocs/op
BenchmarkProcess/Kaiburr-6144-16                         	     652	   1825427 ns/op	  32.01 MB/s	  217184 B/op	      97 allocs/op
BenchmarkProcess/Kaiburr-6144-16                         	     661	   1815914 ns/op	  32.17 MB/s	  217184 B/op	      97 allocs/op
BenchmarkProcess/Kaiburr-6144-16                         	     658	   1809992 ns/op	  32.28 MB/s	  217184 B/op	      97 allocs/op
BenchmarkProcess/DHKEM-secp256k1-16                      	    9265	    126627 ns/op	  26.32 MB/s	   13328 B/op	      43 allocs/op
BenchmarkProcess/DHKEM-secp256k1-16                      	    9511	    127798 ns/op	  26.08 MB/s	   13328 B/op	      43 allocs/op
BenchmarkProcess/DHKEM-secp256k1-16                      	    9247	    127038 ns/op	  26.24 MB/s	   13328 B/op	      43 allocs/op
BenchmarkProcess/DHKEM-secp256k1-16                      	    9447	    126890 ns/op	  26.27 MB/s	   13328 B/op	      43 allocs/op
BenchmarkProcess/DHKEM-secp256k1-16                      	    9430	    127188 ns/op	  26.21 MB/s	   13328 B/op	      43 allocs/op
BenchmarkProcess/DHKEM-secp384k1-16                      	   13856	     86788 ns/op	  41.86 MB/s	   15200 B/op	      42 allocs/op
BenchmarkProcess/DHKEM-secp384k1-16                      	   13826	     86203 ns/op	  42.14 MB/s	   15200 B/op	      42 allocs/op
BenchmarkProcess/DHKEM-secp384k1-16                      	   14070	     85317 ns/op	  42.58 MB/s	   15200 B/op	      42 allocs/op
BenchmarkProcess/DHKEM-secp384k1-16                      	   14080	     85161 ns/op	  42.66 MB/s	   15200 B/op	      42 allocs/op
BenchmarkProcess/DHKEM-secp384k1-16                      	   14137	     84882 ns/op	  42.80 MB/s	   15200 B/op	      42 allocs/op
BenchmarkProcess/DHKEM-secp256k1+ML-KEM-768-16           	    4726	    247685 ns/op	 101.31 MB/s	   86000 B/op	      80 allocs/op
BenchmarkProcess/DHKEM-secp256k1+ML-KEM-768-16           	    4717	    246884 ns/op	 101.64 MB/s	   86000 B/op	      80 allocs/op
BenchmarkProcess/DHKEM-secp256k1+ML-KEM-768-16           	    4869	    246566 ns/op	 101.77 MB/s	   86000 B/op	      80 allocs/op
BenchmarkProcess/DHKEM-secp256k1+ML-KEM-768-16           	    4839	    246797 ns/op	 101.67 MB/s	   86000 B/op	      80 allocs/op
BenchmarkProcess/DHKEM-secp256k1+ML-KEM-768-16           	    4851	    246873 ns/op	 101.64 MB/s	   86000 B/op	      80 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-768-16           	    5746	    199555 ns/op	 127.25 MB/s	   85952 B/op	      79 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-768-16           	    5953	    200904 ns/op	 126.39 MB/s	   85952 B/op	      79 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-768-16           	    5790	    200039 ns/op	 126.94 MB/s	   85952 B/op	      79 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-768-16           	    6172	    196832 ns/op	 129.01 MB/s	   85952 B/op	      79 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-768-16           	    5950	    197433 ns/op	 128.62 MB/s	   85952 B/op	      79 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-1024-16          	    4720	    251571 ns/op	 139.10 MB/s	  138304 B/op	      81 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-1024-16          	    4692	    249365 ns/op	 140.33 MB/s	  138304 B/op	      81 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-1024-16          	    4838	    251035 ns/op	 139.39 MB/s	  138304 B/op	      81 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-1024-16          	    4784	    252259 ns/op	 138.72 MB/s	  138304 B/op	      81 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-1024-16          	    4544	    258329 ns/op	 135.46 MB/s	  138304 B/op	      81 allocs/op
PASS
ok  	github.com/roasbeef/pq-sphinx	131.957s
?   	github.com/roasbeef/pq-sphinx/cmd/onionsize	[no test files]
goos: linux
goarch: amd64
pkg: github.com/roasbeef/pq-sphinx/kem
cpu: 13th Gen Intel(R) Core(TM) i9-13900K
BenchmarkKEM/ML-KEM-512/DeriveKeyPair-16         	   44572	     27088 ns/op	    5024 B/op	      12 allocs/op
BenchmarkKEM/ML-KEM-512/DeriveKeyPair-16         	   44768	     26768 ns/op	    5024 B/op	      12 allocs/op
BenchmarkKEM/ML-KEM-512/DeriveKeyPair-16         	   44894	     26734 ns/op	    5024 B/op	      12 allocs/op
BenchmarkKEM/ML-KEM-512/DeriveKeyPair-16         	   41731	     27244 ns/op	    5024 B/op	      12 allocs/op
BenchmarkKEM/ML-KEM-512/DeriveKeyPair-16         	   44767	     26915 ns/op	    5024 B/op	      12 allocs/op
BenchmarkKEM/ML-KEM-512/Encapsulate-16           	   38580	     30999 ns/op	    4256 B/op	      12 allocs/op
BenchmarkKEM/ML-KEM-512/Encapsulate-16           	   38833	     30851 ns/op	    4256 B/op	      12 allocs/op
BenchmarkKEM/ML-KEM-512/Encapsulate-16           	   38876	     30996 ns/op	    4256 B/op	      12 allocs/op
BenchmarkKEM/ML-KEM-512/Encapsulate-16           	   38806	     31162 ns/op	    4256 B/op	      12 allocs/op
BenchmarkKEM/ML-KEM-512/Encapsulate-16           	   38624	     30868 ns/op	    4256 B/op	      12 allocs/op
BenchmarkKEM/ML-KEM-512/Decapsulate-16           	   27171	     43976 ns/op	    4288 B/op	      13 allocs/op
BenchmarkKEM/ML-KEM-512/Decapsulate-16           	   27294	     44028 ns/op	    4288 B/op	      13 allocs/op
BenchmarkKEM/ML-KEM-512/Decapsulate-16           	   27312	     43927 ns/op	    4288 B/op	      13 allocs/op
BenchmarkKEM/ML-KEM-512/Decapsulate-16           	   27314	     43911 ns/op	    4288 B/op	      13 allocs/op
BenchmarkKEM/ML-KEM-512/Decapsulate-16           	   27250	     44054 ns/op	    4288 B/op	      13 allocs/op
BenchmarkKEM/ML-KEM-768/DeriveKeyPair-16         	   28663	     41815 ns/op	    6944 B/op	      14 allocs/op
BenchmarkKEM/ML-KEM-768/DeriveKeyPair-16         	   28672	     41796 ns/op	    6944 B/op	      14 allocs/op
BenchmarkKEM/ML-KEM-768/DeriveKeyPair-16         	   28562	     42060 ns/op	    6944 B/op	      14 allocs/op
BenchmarkKEM/ML-KEM-768/DeriveKeyPair-16         	   28494	     41893 ns/op	    6944 B/op	      14 allocs/op
BenchmarkKEM/ML-KEM-768/DeriveKeyPair-16         	   28252	     42173 ns/op	    6944 B/op	      14 allocs/op
BenchmarkKEM/ML-KEM-768/Encapsulate-16           	   25516	     47079 ns/op	    5792 B/op	      14 allocs/op
BenchmarkKEM/ML-KEM-768/Encapsulate-16           	   24855	     47544 ns/op	    5792 B/op	      14 allocs/op
BenchmarkKEM/ML-KEM-768/Encapsulate-16           	   25303	     47304 ns/op	    5792 B/op	      14 allocs/op
BenchmarkKEM/ML-KEM-768/Encapsulate-16           	   24946	     47339 ns/op	    5792 B/op	      14 allocs/op
BenchmarkKEM/ML-KEM-768/Encapsulate-16           	   25236	     47149 ns/op	    5792 B/op	      14 allocs/op
BenchmarkKEM/ML-KEM-768/Decapsulate-16           	   18526	     64630 ns/op	    5824 B/op	      15 allocs/op
BenchmarkKEM/ML-KEM-768/Decapsulate-16           	   18495	     65044 ns/op	    5824 B/op	      15 allocs/op
BenchmarkKEM/ML-KEM-768/Decapsulate-16           	   18453	     64885 ns/op	    5824 B/op	      15 allocs/op
BenchmarkKEM/ML-KEM-768/Decapsulate-16           	   18487	     64705 ns/op	    5824 B/op	      15 allocs/op
BenchmarkKEM/ML-KEM-768/Decapsulate-16           	   18457	     64838 ns/op	    5824 B/op	      15 allocs/op
BenchmarkKEM/ML-KEM-1024/DeriveKeyPair-16        	   19196	     62328 ns/op	    9248 B/op	      16 allocs/op
BenchmarkKEM/ML-KEM-1024/DeriveKeyPair-16        	   19032	     62749 ns/op	    9248 B/op	      16 allocs/op
BenchmarkKEM/ML-KEM-1024/DeriveKeyPair-16        	   19226	     62482 ns/op	    9248 B/op	      16 allocs/op
BenchmarkKEM/ML-KEM-1024/DeriveKeyPair-16        	   18771	     63188 ns/op	    9248 B/op	      16 allocs/op
BenchmarkKEM/ML-KEM-1024/DeriveKeyPair-16        	   19095	     63167 ns/op	    9248 B/op	      16 allocs/op
BenchmarkKEM/ML-KEM-1024/Encapsulate-16          	   17704	     67811 ns/op	    7712 B/op	      16 allocs/op
BenchmarkKEM/ML-KEM-1024/Encapsulate-16          	   17571	     68287 ns/op	    7712 B/op	      16 allocs/op
BenchmarkKEM/ML-KEM-1024/Encapsulate-16          	   17665	     68115 ns/op	    7712 B/op	      16 allocs/op
BenchmarkKEM/ML-KEM-1024/Encapsulate-16          	   17335	     69059 ns/op	    7712 B/op	      16 allocs/op
BenchmarkKEM/ML-KEM-1024/Encapsulate-16          	   17512	     68606 ns/op	    7712 B/op	      16 allocs/op
BenchmarkKEM/ML-KEM-1024/Decapsulate-16          	   13180	     90888 ns/op	    7744 B/op	      17 allocs/op
BenchmarkKEM/ML-KEM-1024/Decapsulate-16          	   13143	     91360 ns/op	    7744 B/op	      17 allocs/op
BenchmarkKEM/ML-KEM-1024/Decapsulate-16          	   13203	     90804 ns/op	    7744 B/op	      17 allocs/op
BenchmarkKEM/ML-KEM-1024/Decapsulate-16          	   13159	     91183 ns/op	    7744 B/op	      17 allocs/op
BenchmarkKEM/ML-KEM-1024/Decapsulate-16          	   13188	     90880 ns/op	    7744 B/op	      17 allocs/op
BenchmarkKEM/Kaiburr-1792/DeriveKeyPair-16       	    7428	    161870 ns/op	   17440 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/DeriveKeyPair-16       	    7436	    160990 ns/op	   17440 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/DeriveKeyPair-16       	    7393	    160923 ns/op	   17440 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/DeriveKeyPair-16       	    7506	    166522 ns/op	   17440 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/DeriveKeyPair-16       	    7399	    165506 ns/op	   17440 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/Encapsulate-16         	    7123	    165147 ns/op	   13856 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/Encapsulate-16         	    6811	    166651 ns/op	   13856 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/Encapsulate-16         	    7021	    167236 ns/op	   13856 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/Encapsulate-16         	    7298	    165287 ns/op	   13856 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/Encapsulate-16         	    7311	    166179 ns/op	   13856 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/Decapsulate-16         	    5899	    203671 ns/op	   13888 B/op	      23 allocs/op
BenchmarkKEM/Kaiburr-1792/Decapsulate-16         	    5768	    203571 ns/op	   13888 B/op	      23 allocs/op
BenchmarkKEM/Kaiburr-1792/Decapsulate-16         	    5809	    202922 ns/op	   13888 B/op	      23 allocs/op
BenchmarkKEM/Kaiburr-1792/Decapsulate-16         	    5608	    203904 ns/op	   13888 B/op	      23 allocs/op
BenchmarkKEM/Kaiburr-1792/Decapsulate-16         	    5888	    202689 ns/op	   13888 B/op	      23 allocs/op
BenchmarkKEM/Kaiburr-4608/DeriveKeyPair-16       	    1326	    896199 ns/op	   43808 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/DeriveKeyPair-16       	    1336	    912895 ns/op	   43808 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/DeriveKeyPair-16       	    1348	    893447 ns/op	   43808 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/DeriveKeyPair-16       	    1330	    895576 ns/op	   43808 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/DeriveKeyPair-16       	    1333	    894457 ns/op	   43808 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/Encapsulate-16         	    1336	    901251 ns/op	   34912 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/Encapsulate-16         	    1330	    898422 ns/op	   34912 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/Encapsulate-16         	    1327	    898872 ns/op	   34912 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/Encapsulate-16         	    1312	    906293 ns/op	   34912 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/Encapsulate-16         	    1323	    900943 ns/op	   34912 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/Decapsulate-16         	    1204	    987922 ns/op	   34944 B/op	      45 allocs/op
BenchmarkKEM/Kaiburr-4608/Decapsulate-16         	    1202	    988616 ns/op	   34944 B/op	      45 allocs/op
BenchmarkKEM/Kaiburr-4608/Decapsulate-16         	    1203	    992855 ns/op	   34944 B/op	      45 allocs/op
BenchmarkKEM/Kaiburr-4608/Decapsulate-16         	    1201	   1001708 ns/op	   34944 B/op	      45 allocs/op
BenchmarkKEM/Kaiburr-4608/Decapsulate-16         	    1191	    990167 ns/op	   34944 B/op	      45 allocs/op
BenchmarkKEM/Kaiburr-6144/DeriveKeyPair-16       	     766	   1550385 ns/op	   58912 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/DeriveKeyPair-16       	     769	   1556322 ns/op	   58912 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/DeriveKeyPair-16       	     766	   1554346 ns/op	   58912 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/DeriveKeyPair-16       	     769	   1549734 ns/op	   58912 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/DeriveKeyPair-16       	     766	   1553555 ns/op	   58912 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/Encapsulate-16         	     765	   1558409 ns/op	   47520 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/Encapsulate-16         	     763	   1559499 ns/op	   47520 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/Encapsulate-16         	     750	   1566939 ns/op	   47520 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/Encapsulate-16         	     753	   1562510 ns/op	   47520 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/Encapsulate-16         	     765	   1557436 ns/op	   47520 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/Decapsulate-16         	     714	   1675817 ns/op	   47552 B/op	      57 allocs/op
BenchmarkKEM/Kaiburr-6144/Decapsulate-16         	     714	   1676976 ns/op	   47552 B/op	      57 allocs/op
BenchmarkKEM/Kaiburr-6144/Decapsulate-16         	     715	   1674849 ns/op	   47552 B/op	      57 allocs/op
BenchmarkKEM/Kaiburr-6144/Decapsulate-16         	     716	   1676626 ns/op	   47552 B/op	      57 allocs/op
BenchmarkKEM/Kaiburr-6144/Decapsulate-16         	     715	   1676148 ns/op	   47552 B/op	      57 allocs/op
BenchmarkKEM/DHKEM-secp256k1/DeriveKeyPair-16    	   40107	     29947 ns/op	     272 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/DeriveKeyPair-16    	   40004	     29935 ns/op	     272 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/DeriveKeyPair-16    	   39828	     29998 ns/op	     272 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/DeriveKeyPair-16    	   40008	     29915 ns/op	     272 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/DeriveKeyPair-16    	   40018	     29912 ns/op	     272 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Encapsulate-16      	    7729	    154344 ns/op	     304 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Encapsulate-16      	    7774	    154128 ns/op	     304 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Encapsulate-16      	    7628	    154076 ns/op	     304 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Encapsulate-16      	    7533	    154111 ns/op	     304 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Encapsulate-16      	    7719	    154043 ns/op	     304 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Decapsulate-16      	    9702	    116195 ns/op	     144 B/op	       3 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Decapsulate-16      	   10000	    116107 ns/op	     144 B/op	       3 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Decapsulate-16      	   10000	    116068 ns/op	     144 B/op	       3 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Decapsulate-16      	   10000	    116074 ns/op	     144 B/op	       3 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Decapsulate-16      	   10000	    116012 ns/op	     144 B/op	       3 allocs/op
BenchmarkKEM/DHKEM-secp384k1/DeriveKeyPair-16    	   39441	     30315 ns/op	     224 B/op	       5 allocs/op
BenchmarkKEM/DHKEM-secp384k1/DeriveKeyPair-16    	   39456	     30329 ns/op	     224 B/op	       5 allocs/op
BenchmarkKEM/DHKEM-secp384k1/DeriveKeyPair-16    	   39330	     30363 ns/op	     224 B/op	       5 allocs/op
BenchmarkKEM/DHKEM-secp384k1/DeriveKeyPair-16    	   39460	     30313 ns/op	     224 B/op	       5 allocs/op
BenchmarkKEM/DHKEM-secp384k1/DeriveKeyPair-16    	   39517	     30310 ns/op	     224 B/op	       5 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Encapsulate-16      	   10000	    102491 ns/op	     192 B/op	       4 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Encapsulate-16      	   10000	    102373 ns/op	     192 B/op	       4 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Encapsulate-16      	   10000	    102312 ns/op	     192 B/op	       4 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Encapsulate-16      	   10000	    102454 ns/op	     192 B/op	       4 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Encapsulate-16      	   10000	    102512 ns/op	     192 B/op	       4 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Decapsulate-16      	   16638	     72094 ns/op	      96 B/op	       2 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Decapsulate-16      	   16599	     72184 ns/op	      96 B/op	       2 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Decapsulate-16      	   16640	     72057 ns/op	      96 B/op	       2 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Decapsulate-16      	   16647	     72104 ns/op	      96 B/op	       2 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Decapsulate-16      	   16447	     72698 ns/op	      96 B/op	       2 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/DeriveKeyPair-16         	   16020	     74283 ns/op	    8608 B/op	      23 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/DeriveKeyPair-16         	   16478	     74380 ns/op	    8608 B/op	      23 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/DeriveKeyPair-16         	   16407	     72932 ns/op	    8608 B/op	      23 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/DeriveKeyPair-16         	   16459	     73457 ns/op	    8608 B/op	      23 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/DeriveKeyPair-16         	   16474	     73152 ns/op	    8608 B/op	      23 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Encapsulate-16           	    6045	    198948 ns/op	    8528 B/op	      43 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Encapsulate-16           	    6072	    198275 ns/op	    8528 B/op	      43 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Encapsulate-16           	    6068	    198190 ns/op	    8528 B/op	      43 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Encapsulate-16           	    6073	    198091 ns/op	    8528 B/op	      43 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Encapsulate-16           	    6075	    199072 ns/op	    8528 B/op	      43 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Decapsulate-16           	    6397	    189668 ns/op	    7248 B/op	      40 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Decapsulate-16           	    6384	    188677 ns/op	    7248 B/op	      40 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Decapsulate-16           	    6297	    188511 ns/op	    7248 B/op	      40 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Decapsulate-16           	    6307	    188116 ns/op	    7248 B/op	      40 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Decapsulate-16           	    6338	    188467 ns/op	    7248 B/op	      40 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/DeriveKeyPair-16         	   16466	     72776 ns/op	    8560 B/op	      22 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/DeriveKeyPair-16         	   16477	     72709 ns/op	    8560 B/op	      22 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/DeriveKeyPair-16         	   16440	     72780 ns/op	    8560 B/op	      22 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/DeriveKeyPair-16         	   15918	     74579 ns/op	    8560 B/op	      22 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/DeriveKeyPair-16         	   16494	     72681 ns/op	    8560 B/op	      22 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Encapsulate-16           	    7742	    155203 ns/op	    8416 B/op	      41 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Encapsulate-16           	    7758	    154695 ns/op	    8416 B/op	      41 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Encapsulate-16           	    7580	    155378 ns/op	    8416 B/op	      41 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Encapsulate-16           	    7737	    155524 ns/op	    8416 B/op	      41 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Encapsulate-16           	    7792	    154651 ns/op	    8416 B/op	      41 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Decapsulate-16           	    8637	    141068 ns/op	    7200 B/op	      39 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Decapsulate-16           	    8566	    140176 ns/op	    7200 B/op	      39 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Decapsulate-16           	    8617	    141234 ns/op	    7200 B/op	      39 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Decapsulate-16           	    8442	    141191 ns/op	    7200 B/op	      39 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Decapsulate-16           	    8602	    141065 ns/op	    7200 B/op	      39 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/DeriveKeyPair-16        	   12249	     98478 ns/op	   11376 B/op	      24 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/DeriveKeyPair-16        	   12136	     98488 ns/op	   11376 B/op	      24 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/DeriveKeyPair-16        	   12379	     96442 ns/op	   11376 B/op	      24 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/DeriveKeyPair-16        	   12534	     95577 ns/op	   11376 B/op	      24 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/DeriveKeyPair-16        	   12307	     96921 ns/op	   11376 B/op	      24 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Encapsulate-16          	    6732	    177797 ns/op	   10976 B/op	      43 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Encapsulate-16          	    6789	    176473 ns/op	   10976 B/op	      43 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Encapsulate-16          	    6571	    176717 ns/op	   10976 B/op	      43 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Encapsulate-16          	    6753	    176423 ns/op	   10976 B/op	      43 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Encapsulate-16          	    6796	    176890 ns/op	   10976 B/op	      43 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Decapsulate-16          	    6127	    171158 ns/op	    9120 B/op	      41 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Decapsulate-16          	    6678	    169990 ns/op	    9120 B/op	      41 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Decapsulate-16          	    6984	    176391 ns/op	    9120 B/op	      41 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Decapsulate-16          	    6876	    176662 ns/op	    9120 B/op	      41 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Decapsulate-16          	    7029	    170588 ns/op	    9120 B/op	      41 allocs/op
PASS
ok  	github.com/roasbeef/pq-sphinx/kem	196.187s
```
