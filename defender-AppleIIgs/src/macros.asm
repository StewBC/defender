            macro
&l          _quitgs &p
&l          jsl     $E100A8
            dc      i2'$2029'
            dc      i4'&p'
            mend

            macro
&l          ~TLStartUp
&l          ldx     #$0201
            jsl     $E10000
            mend

            macro
&l          ~TLShutDown
&l          ldx     #$0301
            jsl     $E10000
            mend

            macro
&l          ~MMStartUp
&l          ldx     #$0202
            jsl     $E10000
            mend

            macro
&l          ~MMShutDown &p1
&l          ph2     &p1
            ldx     #$0302
            jsl     $E10000
            mend

            macro
&l          long &a,&b
            lclb    &i
            lclb    &m
&a          amid    &a,1,1
&m          setb    ("&a"="M").or.("&a"="m")
&i          setb    ("&a"="I").or.("&a"="i")
            aif     c:&b=0,.a
&b          amid    &b,1,1
&m          setb    ("&b"="M").or.("&b"="m").or.&m
&i          setb    ("&b"="I").or.("&b"="i").or.&i
.a
&l          rep     #&m*32+&i*16
            aif     .not.&m,.b
            longa   on
.b
            aif     .not.&i,.c
            longi   on
.c
            mend

            macro
&l          short &a,&b
            lclb    &i
            lclb    &m
&a          amid    &a,1,1
&m          setb    ("&a"="M").or.("&a"="m")
&i          setb    ("&a"="I").or.("&a"="i")
            aif     c:&b=0,.a
&b          amid    &b,1,1
&m          setb    ("&b"="M").or.("&b"="m").or.&m
&i          setb    ("&b"="I").or.("&b"="i").or.&i
.a
&l          sep     #&m*32+&i*16
            aif     .not.&m,.b
            longa   off
.b
            aif     .not.&i,.c
            longi   off
.c
            mend

            macro
&l          ph2 &n1
&l          pea     &n1
            mend
