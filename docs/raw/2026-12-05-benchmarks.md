# Benchmark run, 2026-12-05

Output of the benchmarks in `bench_test.go` and `kem/bench_test.go`, run on
a Linux host, and of a baseline benchmark of lightning-onion v1.4.0 run on
the same host in the same session. Kept verbatim. The wiki page
`docs/wiki/implementation/benchmarks.md` is computed from this file.

Host: 13th Gen Intel Core i9-13900K, Linux 5.15.0-58, linux/amd64, Go
1.27.3. The load average was between 2 and 4 on 32 logical CPUs during the
run. Each command was pinned to logical CPUs 0 to 15 with `taskset`.

## This repository

Command: `taskset -c 0-15 go test -run xxx -bench . -count 5 ./...`, on the
tree at commit `3fb1257` plus the two benchmark files.

```text
goos: linux
goarch: amd64
pkg: github.com/roasbeef/pq-sphinx
cpu: 13th Gen Intel(R) Core(TM) i9-13900K
BenchmarkNewPacket/ML-KEM-512-16         	    2826	    414335 ns/op	  215025 B/op	     185 allocs/op
BenchmarkNewPacket/ML-KEM-512-16         	    2862	    410812 ns/op	  215017 B/op	     185 allocs/op
BenchmarkNewPacket/ML-KEM-512-16         	    2962	    405647 ns/op	  215017 B/op	     185 allocs/op
BenchmarkNewPacket/ML-KEM-512-16         	    3021	    408903 ns/op	  215019 B/op	     185 allocs/op
BenchmarkNewPacket/ML-KEM-512-16         	    2908	    410206 ns/op	  215017 B/op	     185 allocs/op
BenchmarkNewPacket/ML-KEM-768-16         	    2173	    545397 ns/op	  285290 B/op	     185 allocs/op
BenchmarkNewPacket/ML-KEM-768-16         	    2179	    546367 ns/op	  285290 B/op	     185 allocs/op
BenchmarkNewPacket/ML-KEM-768-16         	    2215	    545021 ns/op	  285291 B/op	     185 allocs/op
BenchmarkNewPacket/ML-KEM-768-16         	    2206	    547657 ns/op	  285290 B/op	     185 allocs/op
BenchmarkNewPacket/ML-KEM-768-16         	    2116	    558909 ns/op	  285290 B/op	     185 allocs/op
BenchmarkNewPacket/ML-KEM-1024-16        	    1629	    759102 ns/op	  411754 B/op	     185 allocs/op
BenchmarkNewPacket/ML-KEM-1024-16        	    1606	    752087 ns/op	  411755 B/op	     185 allocs/op
BenchmarkNewPacket/ML-KEM-1024-16        	    1588	    753627 ns/op	  411755 B/op	     185 allocs/op
BenchmarkNewPacket/ML-KEM-1024-16        	    1555	    753878 ns/op	  411755 B/op	     185 allocs/op
BenchmarkNewPacket/ML-KEM-1024-16        	    1580	    749904 ns/op	  411755 B/op	     185 allocs/op
BenchmarkNewPacket/Kaiburr-1792-16       	     554	   2185022 ns/op	  787692 B/op	     285 allocs/op
BenchmarkNewPacket/Kaiburr-1792-16       	     556	   2237727 ns/op	  787692 B/op	     285 allocs/op
BenchmarkNewPacket/Kaiburr-1792-16       	     546	   2252695 ns/op	  787693 B/op	     285 allocs/op
BenchmarkNewPacket/Kaiburr-1792-16       	     490	   2259063 ns/op	  787692 B/op	     285 allocs/op
BenchmarkNewPacket/Kaiburr-1792-16       	     547	   2251161 ns/op	  787693 B/op	     285 allocs/op
BenchmarkNewPacket/Kaiburr-4608-16       	     202	   5910371 ns/op	  909870 B/op	     395 allocs/op
BenchmarkNewPacket/Kaiburr-4608-16       	     198	   5957871 ns/op	  909871 B/op	     395 allocs/op
BenchmarkNewPacket/Kaiburr-4608-16       	     206	   5794125 ns/op	  909869 B/op	     395 allocs/op
BenchmarkNewPacket/Kaiburr-4608-16       	     205	   5786439 ns/op	  909871 B/op	     395 allocs/op
BenchmarkNewPacket/Kaiburr-4608-16       	     206	   5805275 ns/op	  909868 B/op	     395 allocs/op
BenchmarkNewPacket/Kaiburr-6144-16       	     132	   9056799 ns/op	  920940 B/op	     454 allocs/op
BenchmarkNewPacket/Kaiburr-6144-16       	     132	   9013181 ns/op	  920939 B/op	     454 allocs/op
BenchmarkNewPacket/Kaiburr-6144-16       	     133	   9185721 ns/op	  920940 B/op	     454 allocs/op
BenchmarkNewPacket/Kaiburr-6144-16       	     130	   9100250 ns/op	  920941 B/op	     454 allocs/op
BenchmarkNewPacket/Kaiburr-6144-16       	     129	   9151662 ns/op	  920938 B/op	     454 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1-16    	    1448	    824434 ns/op	   51336 B/op	     205 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1-16    	    1449	    826452 ns/op	   51336 B/op	     205 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1-16    	    1449	    829513 ns/op	   51336 B/op	     205 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1-16    	    1455	    835080 ns/op	   51336 B/op	     205 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1-16    	    1458	    827364 ns/op	   51336 B/op	     205 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1-16    	    1962	    607114 ns/op	   57560 B/op	     195 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1-16    	    1954	    606019 ns/op	   57560 B/op	     195 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1-16    	    1969	    618604 ns/op	   57560 B/op	     195 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1-16    	    1954	    615126 ns/op	   57560 B/op	     195 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1-16    	    1962	    620820 ns/op	   57560 B/op	     195 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1+ML-KEM-768-16         	     902	   1316292 ns/op	  309881 B/op	     330 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1+ML-KEM-768-16         	     903	   1323622 ns/op	  309881 B/op	     330 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1+ML-KEM-768-16         	     909	   1311845 ns/op	  309881 B/op	     330 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1+ML-KEM-768-16         	     898	   1317764 ns/op	  309881 B/op	     330 allocs/op
BenchmarkNewPacket/DHKEM-secp256k1+ML-KEM-768-16         	     913	   1317981 ns/op	  309881 B/op	     330 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-768-16         	    1101	   1094061 ns/op	  309401 B/op	     320 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-768-16         	    1096	   1098045 ns/op	  309401 B/op	     320 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-768-16         	    1084	   1104956 ns/op	  309401 B/op	     320 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-768-16         	    1104	   1096714 ns/op	  309400 B/op	     320 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-768-16         	    1092	   1091048 ns/op	  309400 B/op	     320 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-1024-16        	     919	   1316044 ns/op	  477465 B/op	     320 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-1024-16        	     913	   1301073 ns/op	  477465 B/op	     320 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-1024-16        	     930	   1292583 ns/op	  477465 B/op	     320 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-1024-16        	     922	   1293133 ns/op	  477465 B/op	     320 allocs/op
BenchmarkNewPacket/DHKEM-secp384k1+ML-KEM-1024-16        	     927	   1294191 ns/op	  477466 B/op	     320 allocs/op
BenchmarkProcess/ML-KEM-512-16                           	    1159	   1024309 ns/op	  17.61 MB/s	   59584 B/op	      41 allocs/op
BenchmarkProcess/ML-KEM-512-16                           	    1162	   1023712 ns/op	  17.62 MB/s	   59584 B/op	      41 allocs/op
BenchmarkProcess/ML-KEM-512-16                           	    1161	   1026726 ns/op	  17.56 MB/s	   59584 B/op	      41 allocs/op
BenchmarkProcess/ML-KEM-512-16                           	    1174	   1022335 ns/op	  17.64 MB/s	   59584 B/op	      41 allocs/op
BenchmarkProcess/ML-KEM-512-16                           	    1150	   1024764 ns/op	  17.60 MB/s	   59584 B/op	      41 allocs/op
BenchmarkProcess/ML-KEM-768-16                           	     882	   1356220 ns/op	  18.02 MB/s	   78784 B/op	      41 allocs/op
BenchmarkProcess/ML-KEM-768-16                           	     871	   1360383 ns/op	  17.96 MB/s	   78784 B/op	      41 allocs/op
BenchmarkProcess/ML-KEM-768-16                           	     885	   1367161 ns/op	  17.87 MB/s	   78784 B/op	      41 allocs/op
BenchmarkProcess/ML-KEM-768-16                           	     890	   1362059 ns/op	  17.94 MB/s	   78784 B/op	      41 allocs/op
BenchmarkProcess/ML-KEM-768-16                           	     865	   1365755 ns/op	  17.89 MB/s	   78784 B/op	      41 allocs/op
BenchmarkProcess/ML-KEM-1024-16                          	     637	   1871770 ns/op	  18.18 MB/s	  104640 B/op	      41 allocs/op
BenchmarkProcess/ML-KEM-1024-16                          	     644	   1859651 ns/op	  18.30 MB/s	  104640 B/op	      41 allocs/op
BenchmarkProcess/ML-KEM-1024-16                          	     637	   1871148 ns/op	  18.19 MB/s	  104640 B/op	      41 allocs/op
BenchmarkProcess/ML-KEM-1024-16                          	     643	   1858151 ns/op	  18.32 MB/s	  104640 B/op	      41 allocs/op
BenchmarkProcess/ML-KEM-1024-16                          	     650	   1883655 ns/op	  18.07 MB/s	  104640 B/op	      41 allocs/op
BenchmarkProcess/Kaiburr-1792-16                         	    3140	    351223 ns/op	 182.54 MB/s	  219360 B/op	      63 allocs/op
BenchmarkProcess/Kaiburr-1792-16                         	    3373	    349142 ns/op	 183.63 MB/s	  219360 B/op	      63 allocs/op
BenchmarkProcess/Kaiburr-1792-16                         	    3328	    345542 ns/op	 185.54 MB/s	  219360 B/op	      63 allocs/op
BenchmarkProcess/Kaiburr-1792-16                         	    3470	    346954 ns/op	 184.79 MB/s	  219360 B/op	      63 allocs/op
BenchmarkProcess/Kaiburr-1792-16                         	    3390	    356204 ns/op	 179.99 MB/s	  219360 B/op	      63 allocs/op
BenchmarkProcess/Kaiburr-4608-16                         	    1059	   1128391 ns/op	  52.69 MB/s	  226080 B/op	      85 allocs/op
BenchmarkProcess/Kaiburr-4608-16                         	    1044	   1146833 ns/op	  51.84 MB/s	  226080 B/op	      85 allocs/op
BenchmarkProcess/Kaiburr-4608-16                         	    1058	   1148352 ns/op	  51.78 MB/s	  226080 B/op	      85 allocs/op
BenchmarkProcess/Kaiburr-4608-16                         	    1060	   1131296 ns/op	  52.56 MB/s	  226080 B/op	      85 allocs/op
BenchmarkProcess/Kaiburr-4608-16                         	    1056	   1128136 ns/op	  52.70 MB/s	  226080 B/op	      85 allocs/op
BenchmarkProcess/Kaiburr-6144-16                         	     661	   1805044 ns/op	  32.37 MB/s	  217184 B/op	      97 allocs/op
BenchmarkProcess/Kaiburr-6144-16                         	     661	   1822404 ns/op	  32.06 MB/s	  217184 B/op	      97 allocs/op
BenchmarkProcess/Kaiburr-6144-16                         	     660	   1841562 ns/op	  31.73 MB/s	  217185 B/op	      97 allocs/op
BenchmarkProcess/Kaiburr-6144-16                         	     655	   1820453 ns/op	  32.09 MB/s	  217184 B/op	      97 allocs/op
BenchmarkProcess/Kaiburr-6144-16                         	     652	   1820568 ns/op	  32.09 MB/s	  217184 B/op	      97 allocs/op
BenchmarkProcess/DHKEM-secp256k1-16                      	    9182	    126735 ns/op	  26.30 MB/s	   13328 B/op	      43 allocs/op
BenchmarkProcess/DHKEM-secp256k1-16                      	    9528	    127027 ns/op	  26.24 MB/s	   13328 B/op	      43 allocs/op
BenchmarkProcess/DHKEM-secp256k1-16                      	    9513	    127403 ns/op	  26.16 MB/s	   13328 B/op	      43 allocs/op
BenchmarkProcess/DHKEM-secp256k1-16                      	    9276	    126759 ns/op	  26.29 MB/s	   13328 B/op	      43 allocs/op
BenchmarkProcess/DHKEM-secp256k1-16                      	    9505	    127901 ns/op	  26.06 MB/s	   13328 B/op	      43 allocs/op
BenchmarkProcess/DHKEM-secp384k1-16                      	   14044	     85391 ns/op	  42.55 MB/s	   15200 B/op	      42 allocs/op
BenchmarkProcess/DHKEM-secp384k1-16                      	   14082	     85508 ns/op	  42.49 MB/s	   15200 B/op	      42 allocs/op
BenchmarkProcess/DHKEM-secp384k1-16                      	   13856	     87339 ns/op	  41.60 MB/s	   15200 B/op	      42 allocs/op
BenchmarkProcess/DHKEM-secp384k1-16                      	   13800	     86525 ns/op	  41.99 MB/s	   15200 B/op	      42 allocs/op
BenchmarkProcess/DHKEM-secp384k1-16                      	   13687	     87436 ns/op	  41.55 MB/s	   15200 B/op	      42 allocs/op
BenchmarkProcess/DHKEM-secp256k1+ML-KEM-768-16           	     712	   1683329 ns/op	  14.91 MB/s	   80208 B/op	      66 allocs/op
BenchmarkProcess/DHKEM-secp256k1+ML-KEM-768-16           	     703	   1693025 ns/op	  14.82 MB/s	   80208 B/op	      66 allocs/op
BenchmarkProcess/DHKEM-secp256k1+ML-KEM-768-16           	     712	   1683783 ns/op	  14.90 MB/s	   80208 B/op	      66 allocs/op
BenchmarkProcess/DHKEM-secp256k1+ML-KEM-768-16           	     712	   1708281 ns/op	  14.69 MB/s	   80208 B/op	      66 allocs/op
BenchmarkProcess/DHKEM-secp256k1+ML-KEM-768-16           	     711	   1685565 ns/op	  14.89 MB/s	   80208 B/op	      66 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-768-16           	     726	   1652282 ns/op	  15.37 MB/s	   80160 B/op	      65 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-768-16           	     718	   1646509 ns/op	  15.42 MB/s	   80160 B/op	      65 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-768-16           	     727	   1653393 ns/op	  15.36 MB/s	   80160 B/op	      65 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-768-16           	     726	   1645116 ns/op	  15.44 MB/s	   80160 B/op	      65 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-768-16           	     730	   1641638 ns/op	  15.47 MB/s	   80160 B/op	      65 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-1024-16          	     543	   2213889 ns/op	  15.81 MB/s	  130592 B/op	      65 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-1024-16          	     538	   2210743 ns/op	  15.83 MB/s	  130592 B/op	      65 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-1024-16          	     534	   2217558 ns/op	  15.78 MB/s	  130592 B/op	      65 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-1024-16          	     538	   2228115 ns/op	  15.71 MB/s	  130592 B/op	      65 allocs/op
BenchmarkProcess/DHKEM-secp384k1+ML-KEM-1024-16          	     540	   2213287 ns/op	  15.81 MB/s	  130592 B/op	      65 allocs/op
PASS
ok  	github.com/roasbeef/pq-sphinx	132.033s
?   	github.com/roasbeef/pq-sphinx/cmd/onionsize	[no test files]
goos: linux
goarch: amd64
pkg: github.com/roasbeef/pq-sphinx/kem
cpu: 13th Gen Intel(R) Core(TM) i9-13900K
BenchmarkKEM/ML-KEM-512/DeriveKeyPair-16         	   67364	     16662 ns/op	    5320 B/op	       7 allocs/op
BenchmarkKEM/ML-KEM-512/DeriveKeyPair-16         	   78934	     16698 ns/op	    5320 B/op	       7 allocs/op
BenchmarkKEM/ML-KEM-512/DeriveKeyPair-16         	   79894	     16686 ns/op	    5320 B/op	       7 allocs/op
BenchmarkKEM/ML-KEM-512/DeriveKeyPair-16         	   72477	     17749 ns/op	    5320 B/op	       7 allocs/op
BenchmarkKEM/ML-KEM-512/DeriveKeyPair-16         	   81435	     17980 ns/op	    5320 B/op	       7 allocs/op
BenchmarkKEM/ML-KEM-512/Encapsulate-16           	  122668	      8765 ns/op	     800 B/op	       2 allocs/op
BenchmarkKEM/ML-KEM-512/Encapsulate-16           	  138606	      8697 ns/op	     800 B/op	       2 allocs/op
BenchmarkKEM/ML-KEM-512/Encapsulate-16           	  135062	      8723 ns/op	     800 B/op	       2 allocs/op
BenchmarkKEM/ML-KEM-512/Encapsulate-16           	  135819	      8681 ns/op	     800 B/op	       2 allocs/op
BenchmarkKEM/ML-KEM-512/Encapsulate-16           	  136654	      8717 ns/op	     800 B/op	       2 allocs/op
BenchmarkKEM/ML-KEM-512/Decapsulate-16           	   92870	     12831 ns/op	      32 B/op	       1 allocs/op
BenchmarkKEM/ML-KEM-512/Decapsulate-16           	   92973	     12818 ns/op	      32 B/op	       1 allocs/op
BenchmarkKEM/ML-KEM-512/Decapsulate-16           	   92379	     12835 ns/op	      32 B/op	       1 allocs/op
BenchmarkKEM/ML-KEM-512/Decapsulate-16           	   93510	     12838 ns/op	      32 B/op	       1 allocs/op
BenchmarkKEM/ML-KEM-512/Decapsulate-16           	   93679	     12824 ns/op	      32 B/op	       1 allocs/op
BenchmarkKEM/ML-KEM-768/DeriveKeyPair-16         	   38199	     29879 ns/op	    9544 B/op	       7 allocs/op
BenchmarkKEM/ML-KEM-768/DeriveKeyPair-16         	   44330	     28060 ns/op	    9544 B/op	       7 allocs/op
BenchmarkKEM/ML-KEM-768/DeriveKeyPair-16         	   39968	     29705 ns/op	    9544 B/op	       7 allocs/op
BenchmarkKEM/ML-KEM-768/DeriveKeyPair-16         	   33904	     30624 ns/op	    9544 B/op	       7 allocs/op
BenchmarkKEM/ML-KEM-768/DeriveKeyPair-16         	   47065	     28345 ns/op	    9544 B/op	       7 allocs/op
BenchmarkKEM/ML-KEM-768/Encapsulate-16           	   94231	     11847 ns/op	    1184 B/op	       2 allocs/op
BenchmarkKEM/ML-KEM-768/Encapsulate-16           	  100516	     11739 ns/op	    1184 B/op	       2 allocs/op
BenchmarkKEM/ML-KEM-768/Encapsulate-16           	  102049	     11734 ns/op	    1184 B/op	       2 allocs/op
BenchmarkKEM/ML-KEM-768/Encapsulate-16           	  102451	     11673 ns/op	    1184 B/op	       2 allocs/op
BenchmarkKEM/ML-KEM-768/Encapsulate-16           	  102999	     11725 ns/op	    1184 B/op	       2 allocs/op
BenchmarkKEM/ML-KEM-768/Decapsulate-16           	   68626	     17495 ns/op	      32 B/op	       1 allocs/op
BenchmarkKEM/ML-KEM-768/Decapsulate-16           	   68641	     17473 ns/op	      32 B/op	       1 allocs/op
BenchmarkKEM/ML-KEM-768/Decapsulate-16           	   68494	     17475 ns/op	      32 B/op	       1 allocs/op
BenchmarkKEM/ML-KEM-768/Decapsulate-16           	   68348	     17496 ns/op	      32 B/op	       1 allocs/op
BenchmarkKEM/ML-KEM-768/Decapsulate-16           	   68652	     17477 ns/op	      32 B/op	       1 allocs/op
BenchmarkKEM/ML-KEM-1024/DeriveKeyPair-16        	   25856	     50279 ns/op	   14920 B/op	       7 allocs/op
BenchmarkKEM/ML-KEM-1024/DeriveKeyPair-16        	   26943	     50808 ns/op	   14920 B/op	       7 allocs/op
BenchmarkKEM/ML-KEM-1024/DeriveKeyPair-16        	   26710	     45887 ns/op	   14920 B/op	       7 allocs/op
BenchmarkKEM/ML-KEM-1024/DeriveKeyPair-16        	   24714	     47310 ns/op	   14920 B/op	       7 allocs/op
BenchmarkKEM/ML-KEM-1024/DeriveKeyPair-16        	   26289	     46275 ns/op	   14920 B/op	       7 allocs/op
BenchmarkKEM/ML-KEM-1024/Encapsulate-16          	   75651	     15883 ns/op	    1824 B/op	       2 allocs/op
BenchmarkKEM/ML-KEM-1024/Encapsulate-16          	   74026	     15910 ns/op	    1824 B/op	       2 allocs/op
BenchmarkKEM/ML-KEM-1024/Encapsulate-16          	   75550	     15927 ns/op	    1824 B/op	       2 allocs/op
BenchmarkKEM/ML-KEM-1024/Encapsulate-16          	   73810	     16111 ns/op	    1824 B/op	       2 allocs/op
BenchmarkKEM/ML-KEM-1024/Encapsulate-16          	   74336	     16071 ns/op	    1824 B/op	       2 allocs/op
BenchmarkKEM/ML-KEM-1024/Decapsulate-16          	   51238	     23330 ns/op	      32 B/op	       1 allocs/op
BenchmarkKEM/ML-KEM-1024/Decapsulate-16          	   51306	     23315 ns/op	      32 B/op	       1 allocs/op
BenchmarkKEM/ML-KEM-1024/Decapsulate-16          	   51423	     23307 ns/op	      32 B/op	       1 allocs/op
BenchmarkKEM/ML-KEM-1024/Decapsulate-16          	   51505	     23291 ns/op	      32 B/op	       1 allocs/op
BenchmarkKEM/ML-KEM-1024/Decapsulate-16          	   51054	     23342 ns/op	      32 B/op	       1 allocs/op
BenchmarkKEM/Kaiburr-1792/DeriveKeyPair-16       	    7466	    160095 ns/op	   17440 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/DeriveKeyPair-16       	    7466	    160976 ns/op	   17440 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/DeriveKeyPair-16       	    7150	    160495 ns/op	   17440 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/DeriveKeyPair-16       	    7519	    161132 ns/op	   17440 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/DeriveKeyPair-16       	    7364	    162838 ns/op	   17440 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/Encapsulate-16         	    7189	    165190 ns/op	   13856 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/Encapsulate-16         	    7107	    164321 ns/op	   13856 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/Encapsulate-16         	    7086	    165469 ns/op	   13856 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/Encapsulate-16         	    7096	    165170 ns/op	   13856 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/Encapsulate-16         	    7161	    164494 ns/op	   13856 B/op	      22 allocs/op
BenchmarkKEM/Kaiburr-1792/Decapsulate-16         	    5947	    202887 ns/op	   13888 B/op	      23 allocs/op
BenchmarkKEM/Kaiburr-1792/Decapsulate-16         	    5964	    203025 ns/op	   13888 B/op	      23 allocs/op
BenchmarkKEM/Kaiburr-1792/Decapsulate-16         	    5967	    203410 ns/op	   13888 B/op	      23 allocs/op
BenchmarkKEM/Kaiburr-1792/Decapsulate-16         	    5707	    202851 ns/op	   13888 B/op	      23 allocs/op
BenchmarkKEM/Kaiburr-1792/Decapsulate-16         	    5964	    204008 ns/op	   13888 B/op	      23 allocs/op
BenchmarkKEM/Kaiburr-4608/DeriveKeyPair-16       	    1304	    910805 ns/op	   43808 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/DeriveKeyPair-16       	    1249	    906289 ns/op	   43808 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/DeriveKeyPair-16       	    1324	    904434 ns/op	   43808 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/DeriveKeyPair-16       	    1327	    904612 ns/op	   43808 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/DeriveKeyPair-16       	    1291	    905861 ns/op	   43808 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/Encapsulate-16         	    1298	    907201 ns/op	   34912 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/Encapsulate-16         	    1316	    906259 ns/op	   34912 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/Encapsulate-16         	    1326	    900721 ns/op	   34912 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/Encapsulate-16         	    1316	    901452 ns/op	   34912 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/Encapsulate-16         	    1309	    904715 ns/op	   34912 B/op	      44 allocs/op
BenchmarkKEM/Kaiburr-4608/Decapsulate-16         	    1197	    993895 ns/op	   34944 B/op	      45 allocs/op
BenchmarkKEM/Kaiburr-4608/Decapsulate-16         	    1197	    994714 ns/op	   34944 B/op	      45 allocs/op
BenchmarkKEM/Kaiburr-4608/Decapsulate-16         	    1196	    996414 ns/op	   34944 B/op	      45 allocs/op
BenchmarkKEM/Kaiburr-4608/Decapsulate-16         	    1195	    994175 ns/op	   34944 B/op	      45 allocs/op
BenchmarkKEM/Kaiburr-4608/Decapsulate-16         	    1179	    996586 ns/op	   34944 B/op	      45 allocs/op
BenchmarkKEM/Kaiburr-6144/DeriveKeyPair-16       	     759	   1573805 ns/op	   58912 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/DeriveKeyPair-16       	     758	   1573197 ns/op	   58912 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/DeriveKeyPair-16       	     762	   1568496 ns/op	   58912 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/DeriveKeyPair-16       	     757	   1574719 ns/op	   58912 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/DeriveKeyPair-16       	     758	   1571897 ns/op	   58912 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/Encapsulate-16         	     757	   1561840 ns/op	   47520 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/Encapsulate-16         	     764	   1561772 ns/op	   47520 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/Encapsulate-16         	     758	   1564601 ns/op	   47520 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/Encapsulate-16         	     763	   1564909 ns/op	   47520 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/Encapsulate-16         	     762	   1562202 ns/op	   47520 B/op	      56 allocs/op
BenchmarkKEM/Kaiburr-6144/Decapsulate-16         	     709	   1678981 ns/op	   47552 B/op	      57 allocs/op
BenchmarkKEM/Kaiburr-6144/Decapsulate-16         	     711	   1727888 ns/op	   47552 B/op	      57 allocs/op
BenchmarkKEM/Kaiburr-6144/Decapsulate-16         	     712	   1679327 ns/op	   47552 B/op	      57 allocs/op
BenchmarkKEM/Kaiburr-6144/Decapsulate-16         	     710	   1680581 ns/op	   47552 B/op	      57 allocs/op
BenchmarkKEM/Kaiburr-6144/Decapsulate-16         	     709	   1680446 ns/op	   47552 B/op	      57 allocs/op
BenchmarkKEM/DHKEM-secp256k1/DeriveKeyPair-16    	   39459	     30116 ns/op	     272 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/DeriveKeyPair-16    	   39970	     29967 ns/op	     272 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/DeriveKeyPair-16    	   39961	     29971 ns/op	     272 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/DeriveKeyPair-16    	   40050	     29944 ns/op	     272 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/DeriveKeyPair-16    	   39878	     30018 ns/op	     272 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Encapsulate-16      	    7725	    154326 ns/op	     304 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Encapsulate-16      	    7740	    154106 ns/op	     304 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Encapsulate-16      	    7762	    153993 ns/op	     304 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Encapsulate-16      	    7680	    154133 ns/op	     304 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Encapsulate-16      	    7765	    154161 ns/op	     304 B/op	       6 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Decapsulate-16      	   10000	    115995 ns/op	     144 B/op	       3 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Decapsulate-16      	   10000	    116060 ns/op	     144 B/op	       3 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Decapsulate-16      	   10000	    116105 ns/op	     144 B/op	       3 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Decapsulate-16      	   10000	    116156 ns/op	     144 B/op	       3 allocs/op
BenchmarkKEM/DHKEM-secp256k1/Decapsulate-16      	   10000	    116246 ns/op	     144 B/op	       3 allocs/op
BenchmarkKEM/DHKEM-secp384k1/DeriveKeyPair-16    	   39405	     30374 ns/op	     224 B/op	       5 allocs/op
BenchmarkKEM/DHKEM-secp384k1/DeriveKeyPair-16    	   39302	     30435 ns/op	     224 B/op	       5 allocs/op
BenchmarkKEM/DHKEM-secp384k1/DeriveKeyPair-16    	   39548	     30297 ns/op	     224 B/op	       5 allocs/op
BenchmarkKEM/DHKEM-secp384k1/DeriveKeyPair-16    	   39504	     30339 ns/op	     224 B/op	       5 allocs/op
BenchmarkKEM/DHKEM-secp384k1/DeriveKeyPair-16    	   39286	     30375 ns/op	     224 B/op	       5 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Encapsulate-16      	   10000	    102648 ns/op	     192 B/op	       4 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Encapsulate-16      	   10000	    102420 ns/op	     192 B/op	       4 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Encapsulate-16      	   10000	    102410 ns/op	     192 B/op	       4 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Encapsulate-16      	   10000	    102585 ns/op	     192 B/op	       4 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Encapsulate-16      	   10000	    102402 ns/op	     192 B/op	       4 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Decapsulate-16      	   16662	     72007 ns/op	      96 B/op	       2 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Decapsulate-16      	   16641	     72077 ns/op	      96 B/op	       2 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Decapsulate-16      	   16654	     72075 ns/op	      96 B/op	       2 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Decapsulate-16      	   16646	     72070 ns/op	      96 B/op	       2 allocs/op
BenchmarkKEM/DHKEM-secp384k1/Decapsulate-16      	   16666	     72053 ns/op	      96 B/op	       2 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/DeriveKeyPair-16         	   17236	     67346 ns/op	   11208 B/op	      16 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/DeriveKeyPair-16         	   17937	     65180 ns/op	   11208 B/op	      16 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/DeriveKeyPair-16         	   20466	     62671 ns/op	   11208 B/op	      16 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/DeriveKeyPair-16         	   16660	     68737 ns/op	   11208 B/op	      16 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/DeriveKeyPair-16         	   17702	     66603 ns/op	   11208 B/op	      16 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Encapsulate-16           	    7088	    163459 ns/op	    3920 B/op	      31 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Encapsulate-16           	    7080	    163069 ns/op	    3920 B/op	      31 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Encapsulate-16           	    7354	    163557 ns/op	    3920 B/op	      31 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Encapsulate-16           	    7213	    163481 ns/op	    3920 B/op	      31 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Encapsulate-16           	    7231	    164122 ns/op	    3920 B/op	      31 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Decapsulate-16           	    3648	    299778 ns/op	    1456 B/op	      26 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Decapsulate-16           	    4002	    299822 ns/op	    1456 B/op	      26 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Decapsulate-16           	    3908	    299856 ns/op	    1456 B/op	      26 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Decapsulate-16           	    3784	    299518 ns/op	    1456 B/op	      26 allocs/op
BenchmarkKEM/DHKEM-secp256k1+ML-KEM-768/Decapsulate-16           	    3980	    299100 ns/op	    1456 B/op	      26 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/DeriveKeyPair-16         	   18210	     65446 ns/op	   11160 B/op	      15 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/DeriveKeyPair-16         	   17742	     66034 ns/op	   11160 B/op	      15 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/DeriveKeyPair-16         	   17178	     68171 ns/op	   11160 B/op	      15 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/DeriveKeyPair-16         	   16768	     69208 ns/op	   11160 B/op	      15 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/DeriveKeyPair-16         	   17180	     67074 ns/op	   11160 B/op	      15 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Encapsulate-16           	    9898	    120514 ns/op	    3808 B/op	      29 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Encapsulate-16           	    9687	    119345 ns/op	    3808 B/op	      29 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Encapsulate-16           	   10000	    119932 ns/op	    3808 B/op	      29 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Encapsulate-16           	   10000	    119290 ns/op	    3808 B/op	      29 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Encapsulate-16           	   10000	    119855 ns/op	    3808 B/op	      29 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Decapsulate-16           	    4765	    250723 ns/op	    1408 B/op	      25 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Decapsulate-16           	    4777	    250502 ns/op	    1408 B/op	      25 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Decapsulate-16           	    4761	    250706 ns/op	    1408 B/op	      25 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Decapsulate-16           	    4778	    250591 ns/op	    1408 B/op	      25 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-768/Decapsulate-16           	    4737	    250890 ns/op	    1408 B/op	      25 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/DeriveKeyPair-16        	   15417	     83630 ns/op	   17048 B/op	      15 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/DeriveKeyPair-16        	   14065	     85935 ns/op	   17048 B/op	      15 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/DeriveKeyPair-16        	   12446	     96874 ns/op	   17048 B/op	      15 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/DeriveKeyPair-16        	   13672	     89303 ns/op	   17048 B/op	      15 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/DeriveKeyPair-16        	   14986	     81103 ns/op	   17048 B/op	      15 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Encapsulate-16          	    9417	    125762 ns/op	    5088 B/op	      29 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Encapsulate-16          	    8864	    123693 ns/op	    5088 B/op	      29 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Encapsulate-16          	    9150	    123156 ns/op	    5088 B/op	      29 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Encapsulate-16          	    9670	    123688 ns/op	    5088 B/op	      29 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Encapsulate-16          	    9747	    123835 ns/op	    5088 B/op	      29 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Decapsulate-16          	    3825	    313207 ns/op	    1408 B/op	      25 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Decapsulate-16          	    3789	    312613 ns/op	    1408 B/op	      25 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Decapsulate-16          	    3789	    313150 ns/op	    1408 B/op	      25 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Decapsulate-16          	    3825	    312849 ns/op	    1408 B/op	      25 allocs/op
BenchmarkKEM/DHKEM-secp384k1+ML-KEM-1024/Decapsulate-16          	    3788	    313068 ns/op	    1408 B/op	      25 allocs/op
PASS
ok  	github.com/roasbeef/pq-sphinx/kem	196.121s
```

## lightning-onion v1.4.0

Not a dependency of this repository. The benchmark was a separate module
outside the tree, requiring `github.com/lightningnetwork/lightning-onion
v1.4.0`, with this one file. It builds a five-hop route with 99-byte TLV
payloads, as the benchmarks here do, and peels the first hop with
`ReconstructOnionPacket`, which skips the replay log.

```go
package lobench

import (
	"bytes"
	"crypto/sha256"
	"testing"

	"github.com/btcsuite/btcd/btcec/v2"
	sphinx "github.com/lightningnetwork/lightning-onion"
)

const routeHops = 5

// key derives a private key from a label, so runs are repeatable.
func key(label string) *btcec.PrivateKey {
	h := sha256.Sum256([]byte(label))
	k, _ := btcec.PrivKeyFromBytes(h[:])

	return k
}

func setup(b *testing.B) (*sphinx.PaymentPath, []*btcec.PrivateKey) {
	var path sphinx.PaymentPath
	var keys []*btcec.PrivateKey
	for i := 0; i < routeHops; i++ {
		k := key("hop" + string(rune('0'+i)))
		keys = append(keys, k)

		payload, err := sphinx.NewTLVHopPayload(
			bytes.Repeat([]byte{byte(i + 1)}, 99),
		)
		if err != nil {
			b.Fatal(err)
		}
		path[i] = sphinx.OnionHop{
			NodePub: *k.PubKey(), HopPayload: payload,
		}
	}

	return &path, keys
}

var assocData = make([]byte, 32)

func BenchmarkNewPacket(b *testing.B) {
	path, _ := setup(b)
	session := key("session")

	b.ReportAllocs()
	for b.Loop() {
		_, err := sphinx.NewOnionPacket(
			path, session, assocData,
			sphinx.DeterministicPacketFiller,
		)
		if err != nil {
			b.Fatal(err)
		}
	}
}

func BenchmarkProcess(b *testing.B) {
	path, keys := setup(b)
	pkt, err := sphinx.NewOnionPacket(
		path, key("session"), assocData,
		sphinx.DeterministicPacketFiller,
	)
	if err != nil {
		b.Fatal(err)
	}

	var wire bytes.Buffer
	if err := pkt.Encode(&wire); err != nil {
		b.Fatal(err)
	}

	router := sphinx.NewRouter(
		&sphinx.PrivKeyECDH{PrivKey: keys[0]},
		sphinx.NewMemoryReplayLog(),
	)
	if err := router.Start(); err != nil {
		b.Fatal(err)
	}
	defer router.Stop()

	b.SetBytes(int64(wire.Len()))
	b.ReportAllocs()
	for b.Loop() {
		var decoded sphinx.OnionPacket
		err := decoded.Decode(bytes.NewReader(wire.Bytes()))
		if err != nil {
			b.Fatal(err)
		}

		_, err = router.ReconstructOnionPacket(&decoded, assocData)
		if err != nil {
			b.Fatal(err)
		}
	}
}
```

Command: `taskset -c 0-15 go test -run xxx -bench . -count 5`.

```text
goos: linux
goarch: amd64
pkg: lobench
cpu: 13th Gen Intel(R) Core(TM) i9-13900K
BenchmarkNewPacket-16    	    1513	    775901 ns/op	   50972 B/op	     402 allocs/op
BenchmarkNewPacket-16    	    1550	    771155 ns/op	   50968 B/op	     402 allocs/op
BenchmarkNewPacket-16    	    1567	    766571 ns/op	   50968 B/op	     402 allocs/op
BenchmarkNewPacket-16    	    1563	    772776 ns/op	   50968 B/op	     402 allocs/op
BenchmarkNewPacket-16    	    1556	    767064 ns/op	   50968 B/op	     402 allocs/op
BenchmarkProcess-16      	    5134	    237679 ns/op	   5.75 MB/s	   22240 B/op	      52 allocs/op
BenchmarkProcess-16      	    5103	    236640 ns/op	   5.77 MB/s	   22240 B/op	      52 allocs/op
BenchmarkProcess-16      	    5020	    237485 ns/op	   5.75 MB/s	   22240 B/op	      52 allocs/op
BenchmarkProcess-16      	    5167	    235631 ns/op	   5.80 MB/s	   22240 B/op	      52 allocs/op
BenchmarkProcess-16      	    5119	    236739 ns/op	   5.77 MB/s	   22240 B/op	      52 allocs/op
PASS
ok  	lobench	12.041s
model name	: 13th Gen Intel(R) Core(TM) i9-13900K
5.15.0-58-generic
```

## Experiment: symmetric work after an ML-KEM decapsulation

A throwaway benchmark in package `kem`, not kept in the tree. Each
iteration optionally decapsulates, then computes HMAC-SHA256 over a
24,000-byte buffer and runs ChaCha20 over it. "circl768" is `kem.MLKEM768`.
"generic768" is the lattice code of `kem/lattice.go` at ML-KEM-768's
parameters. Two passes each.

```text
BenchmarkX/sym-only-16         	   27216	     43840 ns/op
BenchmarkX/sym-only-16         	   27339	     43792 ns/op
BenchmarkX/circl768+sym-16     	     927	   1291727 ns/op
BenchmarkX/circl768+sym-16     	     925	   1294178 ns/op
BenchmarkX/generic768+sym-16   	   10000	    109156 ns/op
BenchmarkX/generic768+sym-16   	   10000	    109130 ns/op
BenchmarkX/hmac-only-after-circl-16         	     950	   1262163 ns/op
BenchmarkX/hmac-only-after-circl-16         	     944	   1261901 ns/op
BenchmarkX/chacha-only-after-circl-16       	   24644	     48566 ns/op
BenchmarkX/chacha-only-after-circl-16       	   24693	     48539 ns/op
```

## Experiment: the packet benchmarks with the pure Go ML-KEM

The same `Process` and `NewPacket` loops as in `bench_test.go`, with the
lattice code of `kem/lattice.go` at ML-KEM-768's and ML-KEM-1024's
parameters in place of the circl-backed schemes, and the standard library's
`crypto/mlkem` decapsulation for reference. Throwaway code, three passes.

```text
BenchmarkY/Process/generic-ML-KEM-768-16         	    6010	    212135 ns/op
BenchmarkY/Process/generic-ML-KEM-768-16         	    6063	    198336 ns/op
BenchmarkY/Process/generic-ML-KEM-768-16         	    6622	    198675 ns/op
BenchmarkY/NewPacket/generic-ML-KEM-768-16       	    1614	   1020732 ns/op
BenchmarkY/NewPacket/generic-ML-KEM-768-16       	     988	   1069545 ns/op
BenchmarkY/NewPacket/generic-ML-KEM-768-16       	    1209	    977080 ns/op
BenchmarkY/Process/generic-ML-KEM-1024-16        	    3720	    273223 ns/op
BenchmarkY/Process/generic-ML-KEM-1024-16        	    4182	    263639 ns/op
BenchmarkY/Process/generic-ML-KEM-1024-16        	    6016	    196551 ns/op
BenchmarkY/NewPacket/generic-ML-KEM-1024-16      	     819	   1441125 ns/op
BenchmarkY/NewPacket/generic-ML-KEM-1024-16      	     811	   1420460 ns/op
BenchmarkY/NewPacket/generic-ML-KEM-1024-16      	    1011	   1411782 ns/op
BenchmarkY/stdlib768/Decapsulate-16              	   26544	     45267 ns/op
BenchmarkY/stdlib768/Decapsulate-16              	   26540	     45232 ns/op
BenchmarkY/stdlib768/Decapsulate-16              	   26556	     45190 ns/op
BenchmarkZ/generic-ML-KEM-768/Decapsulate-16         	   18186	     65606 ns/op
BenchmarkZ/generic-ML-KEM-768/Decapsulate-16         	   18188	     65468 ns/op
BenchmarkZ/generic-ML-KEM-768/Decapsulate-16         	   18306	     65449 ns/op
BenchmarkZ/generic-ML-KEM-768/Encapsulate-16         	   25204	     47345 ns/op
BenchmarkZ/generic-ML-KEM-768/Encapsulate-16         	   25275	     47622 ns/op
BenchmarkZ/generic-ML-KEM-768/Encapsulate-16         	   25141	     47573 ns/op
BenchmarkZ/generic-ML-KEM-768/DeriveKeyPair-16       	   27913	     43399 ns/op
BenchmarkZ/generic-ML-KEM-768/DeriveKeyPair-16       	   27805	     42797 ns/op
BenchmarkZ/generic-ML-KEM-768/DeriveKeyPair-16       	   27556	     43084 ns/op
BenchmarkZ/generic-ML-KEM-1024/Decapsulate-16        	   13125	     91268 ns/op
BenchmarkZ/generic-ML-KEM-1024/Decapsulate-16        	   13122	     91691 ns/op
BenchmarkZ/generic-ML-KEM-1024/Decapsulate-16        	   13065	     92022 ns/op
BenchmarkZ/generic-ML-KEM-1024/Encapsulate-16        	   17518	     68524 ns/op
BenchmarkZ/generic-ML-KEM-1024/Encapsulate-16        	   17570	     68469 ns/op
BenchmarkZ/generic-ML-KEM-1024/Encapsulate-16        	   17288	     68988 ns/op
BenchmarkZ/generic-ML-KEM-1024/DeriveKeyPair-16      	   18506	     63984 ns/op
BenchmarkZ/generic-ML-KEM-1024/DeriveKeyPair-16      	   18826	     63367 ns/op
BenchmarkZ/generic-ML-KEM-1024/DeriveKeyPair-16      	   19080	     63066 ns/op
```

## A second machine, smoke run only

On an Apple M4 Max (darwin/arm64, Go 1.27.3), a single pass of 200
iterations while the machine was busy with other work. Not a measurement to
quote, kept because it shows the ML-KEM-768 `Process` figure without the
slowdown seen on the Intel host.

```text
BenchmarkProcess/ML-KEM-768-16                           	     200	     74599 ns/op	 327.52 MB/s	   78992 B/op	      41 allocs/op
BenchmarkProcess/DHKEM-secp256k1+ML-KEM-768-16           	     200	    202540 ns/op	 123.89 MB/s	   80416 B/op	      66 allocs/op
BenchmarkKEM/ML-KEM-768/Decapsulate-16           	     200	     28647 ns/op	      32 B/op	       1 allocs/op
BenchmarkKEM/Kaiburr-1792/Decapsulate-16         	     200	    224899 ns/op	   13888 B/op	      23 allocs/op
```
