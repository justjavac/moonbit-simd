// Ground-truth MD5 vectors generated offline with Python `hashlib.md5`.

///|
/// RFC 1321 appendix A.5 official test messages as `Bytes`.
let t_rfc_msgs : Array[Bytes] = [
  b"", b"\x61", b"\x61\x62\x63", b"\x6d\x65\x73\x73\x61\x67\x65\x20\x64\x69\x67\x65\x73\x74",
  b"\x61\x62\x63\x64\x65\x66\x67\x68\x69\x6a\x6b\x6c\x6d\x6e\x6f\x70\x71\x72\x73\x74\x75\x76\x77\x78\x79\x7a",
  b"\x41\x42\x43\x44\x45\x46\x47\x48\x49\x4a\x4b\x4c\x4d\x4e\x4f\x50\x51\x52\x53\x54\x55\x56\x57\x58\x59\x5a\x61\x62\x63\x64\x65\x66\x67\x68\x69\x6a\x6b\x6c\x6d\x6e\x6f\x70\x71\x72\x73\x74\x75\x76\x77\x78\x79\x7a\x30\x31\x32\x33\x34\x35\x36\x37\x38\x39",
  b"\x31\x32\x33\x34\x35\x36\x37\x38\x39\x30\x31\x32\x33\x34\x35\x36\x37\x38\x39\x30\x31\x32\x33\x34\x35\x36\x37\x38\x39\x30\x31\x32\x33\x34\x35\x36\x37\x38\x39\x30\x31\x32\x33\x34\x35\x36\x37\x38\x39\x30\x31\x32\x33\x34\x35\x36\x37\x38\x39\x30\x31\x32\x33\x34\x35\x36\x37\x38\x39\x30\x31\x32\x33\x34\x35\x36\x37\x38\x39\x30",
]

///|
/// Python `hashlib.md5` hex digests aligned with `t_rfc_msgs`.
let t_rfc_hex : Array[String] = [
  "d41d8cd98f00b204e9800998ecf8427e", "0cc175b9c0f1b6a831c399e269772661", "900150983cd24fb0d6963f7d28e17f72",
  "f96b697d7cb7938d525a2f31aaf161d0", "c3fcd3d76192e4007dfb496cca67e13b", "d174ab98d277d9f5a5611c2c9f419d9f",
  "57edf4a22be3c955ac49da2e2107b67a",
]

///|
/// Extra binary, alphabet-delta, and UTF-8 test messages as `Bytes`.
let t_extra_msgs : Array[Bytes] = [
  b"\x61\x62\x63\x64\x62\x63\x64\x65\x63\x64\x65\x66\x64\x65\x66\x67\x65\x66\x67\x68\x66\x67\x68\x69\x67\x68\x69\x6a\x68\x69\x6a\x6b\x69\x6a\x6b\x6c\x6a\x6b\x6c\x6d\x6b\x6c\x6d\x6e\x6c\x6d\x6e\x6f\x6d\x6e\x6f\x70\x6e\x6f\x70\x71",
  b"\xe4\xbd\xa0\xe5\xa5\xbd\xef\xbc\x8c\x4d\x44\x35\x20\xf0\x9f\x8c\x8d\x20\xe2\x80\x94\x20\xce\xba\xcf\x8c\xcf\x83\xce\xbc\xce\xb5",
  b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f\x20\x21\x22\x23\x24\x25\x26\x27\x28\x29\x2a\x2b\x2c\x2d\x2e\x2f\x30\x31\x32\x33\x34\x35\x36\x37\x38\x39\x3a\x3b\x3c\x3d\x3e\x3f\x40\x41\x42\x43\x44\x45\x46\x47\x48\x49\x4a\x4b\x4c\x4d\x4e\x4f\x50\x51\x52\x53\x54\x55\x56\x57\x58\x59\x5a\x5b\x5c\x5d\x5e\x5f\x60\x61\x62\x63\x64\x65\x66\x67\x68\x69\x6a\x6b\x6c\x6d\x6e\x6f\x70\x71\x72\x73\x74\x75\x76\x77\x78\x79\x7a\x7b\x7c\x7d\x7e\x7f\x80\x81\x82\x83\x84\x85\x86\x87\x88\x89\x8a\x8b\x8c\x8d\x8e\x8f\x90\x91\x92\x93\x94\x95\x96\x97\x98\x99\x9a\x9b\x9c\x9d\x9e\x9f\xa0\xa1\xa2\xa3\xa4\xa5\xa6\xa7\xa8\xa9\xaa\xab\xac\xad\xae\xaf\xb0\xb1\xb2\xb3\xb4\xb5\xb6\xb7\xb8\xb9\xba\xbb\xbc\xbd\xbe\xbf\xc0\xc1\xc2\xc3\xc4\xc5\xc6\xc7\xc8\xc9\xca\xcb\xcc\xcd\xce\xcf\xd0\xd1\xd2\xd3\xd4\xd5\xd6\xd7\xd8\xd9\xda\xdb\xdc\xdd\xde\xdf\xe0\xe1\xe2\xe3\xe4\xe5\xe6\xe7\xe8\xe9\xea\xeb\xec\xed\xee\xef\xf0\xf1\xf2\xf3\xf4\xf5\xf6\xf7\xf8\xf9\xfa\xfb\xfc\xfd\xfe\xff",
  b"\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00",
  b"\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff",
]

///|
/// Python `hashlib.md5` hex digests aligned with `t_extra_msgs`.
let t_extra_hex : Array[String] = [
  "8215ef0796a20bcaaae116d3876c664a", "ce115df11d30d02e9a14fa2b8cb70ad4", "e2c865db4162bed963bfaa9ef6ac18f0",
  "348a9791dc41b89796ec3808b5b5262f", "827f263ef9fb63d05499d14fcef32f60",
]

///|
/// Python `hashlib.md5` hex digests for `t_pattern_bytes(320, 7)[0:n]` for
/// every `n` in `0..=300` (index `n` is the expected digest hex of length `n`).
let t_sweep_expected : Array[String] = [
  "d41d8cd98f00b204e9800998ecf8427e", "89e74e640b8c46257a29de0616794d5d", "65dab3a39e72f2509f3f257d86627d26",
  "685e7341789ffe8fd8cf4fab0fd60033", "8ff794a9fa4b5e71b0b9ec0026719057", "5906ed23f7eb30cf13e7e3494db19439",
  "5b916b21619f884489de4e7bb26fcf41", "9dbe5fa58c5a330a7ce0cfe8b2beb981", "6062e15702a04f3115ed5d8bc25ef507",
  "f68fb8026c58ae88488a444aea13a834", "d3c332a0ab422b0d77df0556b88c8eb6", "463fa796ab8108f27fa0f4dc8c4abfdf",
  "358407018773ed6f59e588dd4a7423f4", "be4a938039c07e394146624c4d87a330", "4653f013edc74117925ef580ec839398",
  "5ca70f353668e3594026801c0b6bff8a", "a043ec2db2e4775e0572cccfbf34f4e7", "ea24e1a4a323a791b6be4dba1b43412f",
  "ab6d5d1866728b9f27d4fedaa0c7f0d6", "35c0aad1b027d00c213fbade9f76ebb6", "b10d011dac1ed9cfe42f5ec46fea8717",
  "071ec91df0c9263da0e2edcd6e86380e", "373cee1f3a4dbf6c2bb41ad32cace7fa", "1caffce48a9538204c1092c529715455",
  "42c9e901394f35951c8b0cb6b240a80e", "fdc1315102e5d56a44b128cd4bdb1f69", "19f60e845a7d2fcd7ae1e0436c5310d4",
  "21b8f65f8d25ce058cfda033f95fe486", "ebbd3d897c9e9dbd9f736d00831cef34", "d87ec25e624f1acdb0b1b3e4dfbe2d7e",
  "d299d2e82074f1edea77229e6efaf921", "1730165eeb4f6cce6710a8c55943da5b", "a861bad88f99f9a11e79f589709fb0d7",
  "2f6be80f17c7fed07add961453e7b545", "fb8aeefbd90ffed031fe7f3f7467ed8e", "fb8a4c9aaeeef67db30f07388c68c3e0",
  "25f91fdb14e65b5cc1ebdaf8b030a9d0", "f4581994b36becb073dd553bb4cf34f5", "6c454f521026924d2217cabc57bedc50",
  "29c9efe50ac348e53dfcbdbbcd9097b9", "a82840f7aee50711a8a24238c404c0c4", "85665a1f089e997c6eb44616a98f2bf2",
  "56df72f8c12709893978216dc9f6ac63", "c920497ae1b6bda7d1152914e16703a1", "9f9a731d8c39e30fcffe901d1bf260d4",
  "016ac33f1752f3a60f2cc9549016594d", "8ff1828256e633f7e13ce549f5f9bfd7", "2c2f164cade931a95037a1d975efbc2f",
  "a47b21c83a352da99c6767705245add0", "0204bc14e0c7b632feff48de548f8645", "e2ac664f9412d84e6cc94166139eb6d4",
  "078e33dc007d9b841de0559882ff9f02", "851e97c23fbde1e1c336f608b96a2b75", "ac52b09851a5f456a06c5c9e4e38eb50",
  "df0ebdd96f46a1238d9d54c83d3bf0f4", "b6dccb0935415b677a2fff859710e1d1", "0a5344e5e28c0853e14dfd13616d10a6",
  "3cc8b82e0e6620de07c5d8cf2242c661", "8821c93655dabb73ef3f7086917a8990", "f6e91155437febb3d67d6692e2e45579",
  "dfa74eed9ca5e1d9ab92c9859c30436d", "956582a59baa4ef47e19d1465ad918de", "3486c7e8e33d80c40bed29ecaecaf5ac",
  "9c9d45445c14d361e4a7e9483b94d1e6", "a8c15888d66115f90b48a3f85b970c9e", "d41c047dff0d2dd0d8ce497eeec54511",
  "9c0acc1e546bf0fc35a2b4b00eb8bf39", "fcaeba6aaa7dd11a083975515350cb3b", "8306b73ab927031c2a5d9c8eeb6f72ed",
  "d1d38a4e4a0cf9445597de90478c862c", "b357e0670bd973e8e2f06b4ca52213b7", "c4488513ba1409023f599a9fdc667805",
  "825d75d8d72b1c9f76025697cf72eb88", "c895564ffbfbfd7e2b06ceef038e4797", "d5ae2da375c71c1e8b78cd9530ce8622",
  "480e924a3bb02f04177770556a6f3048", "c5dbe9c0c545a7220064b67e132ecdef", "5a9c127f2ea1fac2cb4acc15db1e1fa0",
  "085defad3045caac7c78403472ad003d", "67d44875f06c1a399ddc238d45588a63", "8d7ace0f8479ee4a20384923b76f74eb",
  "28ae567840fcb67a457c2259fe3d2383", "67cadc55a0e8f69091ee9841ea927c45", "595aa543c87dbb2b474c74406663d7f1",
  "b9b9151e80f0149d9bf105296bab748c", "2e022de7e169a1efaaddcb7f498be3bd", "1ff39d6c16c5f216f2e8c6468d0ea52f",
  "b828c44cc3939704bbb40228777585d2", "31b71262d1ce738129d91cb93bf8938b", "918d139c8af43b402d6482e82a5e4fa6",
  "4100fda6fb6ce0220e9b3b018e42cffc", "9f26808a803fcd58720fe2979c64704c", "87c3b266e4d87143db07939f8ad8d885",
  "a292a659516ba4a7371bf2d24aa7aa21", "8e3254a5f248f33fbdb6aaaff9405848", "3ba6167aa144f498c415c194e5bc921d",
  "1fbc9e8fd06d1e21e50fee3266507e87", "154cd9542630c25adb2bb59f13cab7a4", "5f7b5c0a0e9fe83a5baf69e2cee52d90",
  "c31ebd9183aaea61d20ee20bd3ab56b0", "373eda36206d1603a7bf12cd26f98219", "c83b949276731239ebd3cf2c48c69b43",
  "641455730d18b0ec7a457f6d95e76987", "f529ef147afae04830614a972ef7f307", "faa374951880e1f63cf150bed16a9f52",
  "6cb4ed57903d3519bd5a8b90d2422acc", "7ff9e4662155c2d7bc0c1927a71dfbd6", "addcddd645f88ae6d47a035500ce5d21",
  "683ca4fcfa388f68e677efcfe06cf787", "327276e802da694e493f9d69d023316b", "7eb41ec9c554316d4e2a6b3d08247d2b",
  "3823b4f8075fd7f1f161ec8ed794cb4e", "3946a7d872d0f5a53fb3e158fb1916f9", "d7a95827b8f518e9f8ed30cb8464790f",
  "13d1e117ccb435bbd303a436891a8872", "db9c20af72a0875725186a14b6f86fdb", "ffd6e580373d3a3aaed6b30411515258",
  "92cc4e25ceadf9196ef445604a1980f2", "6e064d6ea79e2cb1f721f67f5beee50c", "a29941eacde4d21a9972000ff8e36036",
  "29c6fb6ce09bee0722ac807112d41cd5", "7e17f94fa229ab446b543e54ecb65104", "e842866b7f7b0a450eb9c2d4228a21ed",
  "d8db5cca1da12e1bd1b60cf857d280aa", "278d9625c40d66768fe099aa447282fc", "52a2e31963f4dbca3c31d6e26da63b8e",
  "670063b0c87a90c3db6dd222d4e9e70f", "36c11ded61e835fdea90ead5d615cfbb", "2be7a02f5442ae3cd224644250d889f2",
  "af779271e5d0edcdb0bee9dde6da035b", "2fcf066dcbb0e5f44701ed8a89885c2d", "c819f41648537a3e71a1e989174bf5cc",
  "aa30c517206f2757992d260061ed5720", "4652d5ed3184eda7059ec7a745311bf6", "639ba85054615e1b8f89ec1a7ab18752",
  "891e662148536d111cec4c6726b95e81", "2001e92e2faad3eaf28b1c11daf64f8f", "e2a8408bc40776d8b0ed19f8e4a50e11",
  "4c5961002211a67f475f44b2bc045014", "967bfed17f00b66750b28af84111875f", "02c8fe74526f449b4e9af0f18e654275",
  "a5776f30a0a0df231776e97c4c18654f", "855afee46d5b9c05be7cb48359471ca0", "5c23410357cdd5ccf490c5070df16609",
  "c2f138468c19ba2c7ed997252665f09d", "acf835f2016be4edc60a91c9464b4564", "15f344709df65cb0ea97f514df2fdffa",
  "6d38483588a5e995f07d19139faea559", "de6d33fe644c6819ea2b70bcee39fa46", "1ab8e602dde01997eee7923741172784",
  "65fd28949901e378ce08f081137bf7f3", "38443ed924428d6aec4077293c5048b0", "f7804e50b04b8083f8e733eb17f05410",
  "841dcacfbd4c139b84d7c36ef7359dc6", "f23a6f95193d83ffe1867273dc2c49ed", "14a4eb0f4f1de6f7238978fbe702a644",
  "11e6b32ce004ba0e42476a6730f6ed44", "9d0cb798e021289fae4fcbb16d11eac5", "9bca8e65b8f73934f9fcfd84b4a708cd",
  "49341245bdd96b21ac0c380cf182c4f5", "d93716e8a68b07800812221b44961d1a", "a37b35a624a5b023ef60b4f148595e03",
  "c5c6f1c0194853949ce476f567ab20b4", "991d424f15cc799905537ab320cc964c", "0f94ecfc2ee459a9126323a8b5bfaacf",
  "1af218d0d1fbe0911e3d1e82750c1b45", "472b7728a1e1888793bf084fb397549b", "e502470e0980851d0d58d1f99a504a27",
  "437e3a9967aeceb0db4d9f44cbc403a7", "4347e4f079db1fcc433644913a690458", "fe7af1ca9cc3b7de0eb41b267049ff5d",
  "055609a77c2174fb8d4b2e888a9024cf", "75ed1a42b39ae25c9c92cfee3e8ae04b", "a11274f857bacb3b4661fb4222143ddb",
  "3733422aa7ba35c847aae1af804493ae", "248829a286dc1174a9be64af2f60f05c", "607c76f30d2ffecae4656fea65bb7dce",
  "aa4dfdfa382c74abc5698afd5e4d4047", "5454fc2ad4393770c80414404544a51f", "4079c274a9d4a6239f0ea6cfb98fbc7b",
  "7609ad7083d76954d0e8c0e5d4de3ea4", "c072f935ebe6844e7c3e5e4c30dae10e", "fc8ea930113f9e287e92cddf9d323304",
  "165b54b3f32ae3527f7f755336d5efe7", "4529d1a5a6a19e402a04cc207eb3a467", "7f4a8bbd1e162f2b5a0906214e2cccb6",
  "38e09afc2875eca635dde92348cc4490", "7bffbfa6f7976d3db368dde42a0a489e", "6af763890d2c53e8318fab39f2b920c0",
  "44447b215dd61e356b01907b1706a848", "79abe0d0d5873ec5b97dce82173b2588", "0c9e5854cfa38c85a8b344dbda2f7896",
  "23b47d832e47f551502a35da8655b02d", "c4cc27bd07b8ee1daf53aa6e89ca2d6c", "a14ea52f86558aff7a62e6616232c7b7",
  "9097f4bd008f5519db92d85b7facecbe", "f9473d3df68552178ef1f90ada28ab5e", "9711a636cf31ab4b8d74991ea1c0306d",
  "c54f7090fa58244f23fc2e44c19e88cb", "c0388ae6f18e8dbc460ad947f7c64f38", "cab67c5d0869d4431e64fa5a3487a8c3",
  "8ce96b69ae619710677401def586814e", "c09109550262addfb920a0065566289f", "617aa0e7e57669bc33df0bc7b24222c7",
  "96320b4d09000c225e9e59cf74f571da", "aeb06239e3f60b6169280ad4670e03e1", "5e3733b433438d0d91c721741c18d6b0",
  "18728bc4792f8176ddc06d3e791f4417", "e55356bc6fd1590a457a041d92ab299e", "88a736d91d0f91049ca233e8f46757fa",
  "5665eaf279d60293f3744c19839970d3", "47f7de7fc503a8f9dcb45f2bf4d15d32", "a210dc838d5ac58190b47845fee691aa",
  "72cd1c528499b94c879d8031ab79763d", "d9197c16164211467ebccb6179cb3d54", "3239e9b8fc80a69076e528a97b4e683c",
  "8c4d7289f50ef31735d732ef7f152ab5", "eb75bf6db8e4ea8bea2a1c11c9082a58", "3f7e68259544a376c0faf80ef8bce221",
  "1476cd1513f8f5231eb480c8ea60348c", "2d21e04158ae1b5ec53ee93950bccd2d", "ff650fddfabcf4ffd5ff33156ac1b916",
  "a8e462ced98c872afe2db18c9fc5d61f", "642db084bc52e4a4e41aad05d8b7007d", "042c24cc895a55c95979633380e5abe0",
  "90c7907c96ab577345dc7e968e7ff74c", "9d109acdfa00dadb7bb6deae4c734db2", "abaf423caf5e06208ccee91adedec60a",
  "1eaa6bb88a1652814d307da757537cbd", "9a9971fde78b4870e3f0d5cd514cec94", "3660e8ff8e4721c7a8133e78f97db690",
  "4f3adfd850d1af7a71d24508e6932092", "c2d51dcec98925a36433baac74c56ae0", "3afa3defa07659edb1fc10661b5234b5",
  "579cbbe210f31464415f594689a4ef20", "36f44e945f7ff01f4285c864a276895f", "e4f75fde98cdf1d3fbcc8c51c0b10eb0",
  "49fb192d76d9b5c899cbcb14dc0c18b5", "1752ceb082224185853012abd342242a", "b3bc7277e34ac809e2a68e0c152d107d",
  "430bb477fd9973c26652026bb937fe6c", "48fe6b6a9bed80af87b5a7e3c8851012", "7fb7f28ec92fd1d18d4ebe1b3085cac2",
  "4800dee4af1626d40c60fd8f75b5681b", "305d88fceb975b943bd089d6b5bf89d6", "7ad51f3fb8c832a09cf21adabfc1d51c",
  "adae2782e81f2c65c9a329594ba2ef4c", "e26699305d3531afeb29b5bcf19b86f6", "45a05922a313dfbe5ec900ba6f2f9a11",
  "1647b80dd97adaeb39d42a0481e43120", "15104c881342be5ad1f9681b3028ed85", "04cde0d222250eecbf6e7fde29cf1a3f",
  "16941463a81c11dac5faeb69dab02575", "1d101efbad86a4d3357d1d8a4ce73593", "3ea32ac35fa13466d6e2c2be2a6cf117",
  "44ac29b16b644b53e839f22a334ab81c", "59ea8adbcf4437ff4f9f0a00bbb06ff8", "72c48fb343a692c2c6e1ff2e7e5a339b",
  "0b9551744e24fc0a2abd1dc20a19bb54", "966f8c78ae7981381fbc2a8a9dceb9f1", "2e742e581eaf875148406654c7cf019f",
  "35b184f41e56c9ac64947742ee8d0a1d", "01c165aa02c5bb3c89271a13fd3b49c5", "a633ca70236dab614e18093d4931b62c",
  "9ecc409b112a93b93b0e50e32d8b11b6", "3136ed1b5a9a9806b2079197a0710a18", "720e4e1d65531b63b1bc598e37e2f172",
  "05cd0cb538e6d20eb09005d42584f7b7", "50fc6fd135289237d5c155e78635877f", "d6b2c68f9d152a44093ae940e793d63f",
  "f8b2cdf2b15b71de3d1fc21e2d9b3d4f", "b03de6a4fcb117a9d71fdf353e2c0e22", "809bbc7a24039dd37839bcd0bab1a10c",
  "d50f9985d95cd91d6db0205298c09488", "d0b09dfea0f1cff3f91dc7b40ecb5bfd", "690f71c143dab20eeeb436c2f891ab7c",
  "bc4c38f2181a6d1b60dc2c0595839847", "22af01b12c50ef942d0e79f09093c37e", "c9e0d4bfc8d21a1fc61d008e9b201d88",
  "4b6323eefd7ea771458222c5852bee90", "8999ad2dfbbaa0af77c85730c6d5e048", "56aa9c474288c452b6bd8c594281df72",
  "226eef09a6feec493973f2d7598d5292", "9f5b9dab3bd0dc9281981c5b300a2a23", "435c9856402b2cd882b4d55d1bec7661",
  "67c80fcae1b644d9b70b5f17fbfe9892", "bbba6284eed44443fb403f8cdee876f8", "fb8df5b5db2bf85b427a26c815901027",
  "2c2ac9c9539cb080e93562a41907e198", "627f22edcef8dee050a4237ca1b1431f", "565a9c59a837f0788a9649e002015569",
  "bb46b4d764457e0dd693d8ac30be22bf", "19d052c798a1be600c798bf21ccc2ec3", "c3509eaf42dc513d26df7849ddfb06bd",
  "73cb2168780f159a79f556d6d8837ef6", "13c79fb93ed9041cf401ac5ccaaa4378", "61d813769c214397e3a2c3dd6e85c227",
  "8ce70bffc007d77732db66b2dd3ad72d", "7097b40f854d71ed6183e1020690b6ca", "033b0f27150ecdcc6adcc92689b14133",
  "155e4646fe41f6a84ec56bc3b83115aa",
]

///|
/// Large/boundary test lengths (`-1` denotes one million `'a'` bytes).
let t_large_lengths : Array[Int32] = [
  4095, 4096, 4097, 65535, 65536, 65537, 1048575, 1048576, 1048577, -1,
]

///|
/// Python `hashlib.md5` hex digests aligned with `t_large_lengths` (pattern
/// seed `11` for non-negative lengths, `'a'` repeated 1,000,000 times for `-1`).
let t_large_expected : Array[String] = [
  "64b2e8a6083920c46f062917eb80f1b0", "0b5fb131df5c3cdba4892d5ccd194abd", "8ac8f5c7d952c1ca6deff8bf2be24797",
  "9855a6a9405ea762eabccd9c7d6f70d3", "53bff63e56a16f0f7f0bcf2b7638518a", "5a36045022cb71e19b557f963f49e758",
  "75a006535a9c598cb21ae467af62c1ec", "f5220f97f59cdd425e28e7d9f2fcd647", "0888681e66c0f6f35c98cb4a7f1e6f4a",
  "7707d6ae4e027c70eea2a935c2296f21",
]

///|
/// Message counts for deterministic Python-anchored `hash_many` batches.
let t_many_counts : Array[Int32] = [0, 1, 2, 3, 4, 5, 7, 8, 13, 16, 31, 64, 70]

///|
/// Per-message length pool used to select message `j` of batch `c` via
/// `t_many_len_pool[(c * 7 + j) % t_many_len_pool.length()]`.
let t_many_len_pool : Array[Int32] = [
  0, 1, 2, 55, 56, 63, 64, 65, 119, 120, 121, 127, 128, 129, 257, 1000,
]

///|
/// Prefix-sum start indices of each batch's digests inside `t_many_expected`.
let t_many_flat_offsets : Array[Int32] = [
  0, 0, 1, 3, 6, 10, 15, 22, 30, 43, 59, 90, 154, 224,
]

///|
/// Flattened Python `hashlib.md5` hex digests for every message of every batch
/// in `t_many_counts`: message `j` of batch `c` is view
/// `backing[off_j:off_j + len_j]` of `backing = t_pattern_bytes(1064, c * 31 + 13)`
/// where `off_j = (c * 3 + j * 5) % 32` and `len_j` comes from `t_many_len_pool`.
let t_many_expected : Array[String] = [
  "895bf5d132f90574bcf2cd2731a5e67b", "eb59f9a3aa10dbf43af5e5a5bfe0eb3b", "2dc1d4e16368a24930295bf6f57c7059",
  "303a6d604687fb2fa3e1daa91b65d092", "eb86b6b88562dc637fe7d01bc0c98ef3", "85bbd7ab0cb0c8ae9e4961fff88790ad",
  "22c2261e3d36b9f19437f3770ad4d32f", "f16c2cde207ddf048fc09fc384a95070", "b89bfdf3a36bbb72acb445182ff4327d",
  "105e8b5cf041dc9116ff2787a1d5c521", "f4e386ded2415bc4262bf9f6a9cd8bf8", "4f873f91545229c5975ed53558c37111",
  "31a56024e997792e11ad8f81e1c66fcc", "d408657248bc22010e15bc56a457d624", "df8fdcf72c6dfe9e1cc276884cce4f46",
  "df5d25b5b4a69b901a3671ac0e44631c", "db6d89564a59e4e4f415ebad4125e6d3", "bd6142932ed9408311303979bb93a0cd",
  "db676810f4c9c617c6494688cf39713f", "7fa8304a3d48feb24d890220cae5dcc6", "594362a2b1bc5da9bc1f58969fe1cc35",
  "d41d8cd98f00b204e9800998ecf8427e", "ab3af8566ddd20d7efc9b314abe90755", "a5a78c142bb62ce535200e460ff14c59",
  "b329a29b5777aaf9e78da10e9e1a0ef4", "44ae0de4776a6d989ac516bc204672a3", "105eee2a33bc159311758d08d0274e79",
  "df55432e7a837c3ef9d6bb61d933a895", "58537b6fbd69a7adfde6b290047b5869", "40721357bc27397597e63848b5de3f0a",
  "ad3c40e65c1e4f87f77d754438222352", "574e852243b50156b19deba7ba68da04", "818edbc040b1c70f0bcf7ca8008f6b62",
  "90ca2dc1b0dabbfbadbfc6dcb7e57c18", "4d91de08e7ac6b3b26ad3f1b26f7ae4b", "e9440ab8558529bba843a70db53f4cf4",
  "0a2324cbc170b566a0cdf78eea82c33f", "7a65e3c6695ad9922c663ef8f796d19e", "d41d8cd98f00b204e9800998ecf8427e",
  "9da8aa9f77119c9219b103922a74e91c", "3296d49049d2bc4aec66c25cdc9bd53e", "226cba6d181dabb9dbb3ca4baca43ea0",
  "8c50e2b703a8c5d2b156daa583596a89", "df904580ec40d4a629961c03854303eb", "d41d8cd98f00b204e9800998ecf8427e",
  "ec87210973d57b582945cafc5fd5dd63", "09818353b650241ed704d1520efdc19d", "9b72438f553bb79a109506cf4684c3b8",
  "51ab9f754b286f66e3adf17d05ff0af5", "17c61774615a034f071950e48ea0082c", "250a89d9e04374436eaa45be2a871bba",
  "489c6e016dc9acfa421045ac97594e14", "7d5448bb784409f97536f138264db436", "cb0c63016b46e27954faebdbd5e3dec0",
  "5eaa6e52451cf17909685154bcfcf65f", "994201695bd2ed439850e9c458f2a19c", "2e2cfefbf85f793ee74d2ecd6a4d128f",
  "489cf21e581fd2404f341e5715595d80", "148585e794ce6bd31622a1175cc62abf", "be147fdc24f9933fd9295bb2e9651281",
  "b0bae1ea7ee2193d16ae5f978f5c43ee", "cbe3298bdf24be72518bea58129da3d2", "8c7c696363c8088dde20c34f6e5bf31b",
  "d6622a04030dfa5e83713e4078cc7e88", "fd611996b79cd90434fccb190f2e0d16", "bdcdc49743da2b21655e1cd0377a1a5f",
  "12c9bb30998177db2e43e963d3bd74c1", "9163c9a7c40e11ae1837cce6d9f31efa", "0df6dbc9ab221115ec430da0a300922c",
  "d41d8cd98f00b204e9800998ecf8427e", "9e688c58a5487b8eaf69c9e1005ad0bf", "c237439c4c366d27458a686825c3e2cb",
  "9511fa991cbea64c141650755f6e4421", "df9437c954f10b9bc935200f348f9647", "f06d49762d90d0dcb4c65ebfbdf6afd5",
  "a35054dcd5a22a8b04f910535ef01c71", "6844164302575ddc6a1f2915606f6023", "4b3347f8c50df8aee692763ce211a111",
  "7e45e5c93f7bdc099772705d3843575c", "5d749baac71929ff26547a06f21ef0aa", "23ee4f06d9293404b1958d8859067728",
  "04bd295344e09b1fa726d3eb05e1adc9", "dcd9500e052fb417f56583429fd94be7", "65f15778fa619bc2ddc65e244630b424",
  "a8e1f4d3d004b29c0efbc4474aa3be0f", "d41d8cd98f00b204e9800998ecf8427e", "6baf106d71ed92d651acfb2f871df4a7",
  "435816fe7badd445df7839879f0f8bb4", "63f5f05a644f697dda94213d2c580903", "6c935d823a2e5a65a31279bd237fa362",
  "626a0dbb3a50de0cb1bea33c3d603ce9", "1c266e367ec3f5ece9dfff8c2cd9e864", "8ee29c0191f3d3ab5001477f336948aa",
  "d41d8cd98f00b204e9800998ecf8427e", "9033e0e305f247c0c3c80d0c7848c8b3", "c4f4e0a1850bd7df19764521435cf351",
  "a1c6b4bd2faa5d772b031fef9830e33b", "6e30b2d7a8bf12023cd56b4f4caee894", "80422623482576f358b1daaa400e7068",
  "fd3777098a12db92dc53ed3022b65bda", "f667b578a3cbae246a478685d17daf71", "4fe2d5a5ce20b1e05d3b5a4474db9e41",
  "55248ff01549404519e8c9f4714e0268", "0dcc118b704186e79ffeff2100cb2de3", "63fe88020f1e2ea957962ce42211ff23",
  "834ed1ec4c79d40315d4f42aa375e8d1", "bff91404d523de5985cc3b8b519bc264", "fa6ad6299ee0d693ad8c909cb588a190",
  "10c6c5db240636f842756051fd04480e", "d41d8cd98f00b204e9800998ecf8427e", "edb907361219fb8d50279eabab0b83b1",
  "96b28cb64415a6ac268af05fd80ee60e", "9b403969bc1b6c01409be527b2e1ceca", "632bc39dce8f130d48b6c366e5ce30e1",
  "2c09810034691856d2d887c9cf9b7e8d", "48d6f3589224de571b084b68a8938a08", "620555e10c88415113a0a2fdfbd78c3c",
  "a977b08a949c5f3a6522dd02d7d7dcf7", "6c693da6dfb510aeb755b88d6cf30848", "2a4c997ddd0e6ddb9685bab7c20bd27b",
  "3eb7d9174fed40ad51ef92eec0312b3e", "0c88b2a1f38025a33c1a2ce2536aabb5", "626a0dbb3a50de0cb1bea33c3d603ce9",
  "1c266e367ec3f5ece9dfff8c2cd9e864", "8ee29c0191f3d3ab5001477f336948aa", "d41d8cd98f00b204e9800998ecf8427e",
  "9033e0e305f247c0c3c80d0c7848c8b3", "c4f4e0a1850bd7df19764521435cf351", "a1c6b4bd2faa5d772b031fef9830e33b",
  "6e30b2d7a8bf12023cd56b4f4caee894", "80422623482576f358b1daaa400e7068", "fd3777098a12db92dc53ed3022b65bda",
  "f667b578a3cbae246a478685d17daf71", "4fe2d5a5ce20b1e05d3b5a4474db9e41", "55248ff01549404519e8c9f4714e0268",
  "0dcc118b704186e79ffeff2100cb2de3", "63fe88020f1e2ea957962ce42211ff23", "834ed1ec4c79d40315d4f42aa375e8d1",
  "bff91404d523de5985cc3b8b519bc264", "fa6ad6299ee0d693ad8c909cb588a190", "10c6c5db240636f842756051fd04480e",
  "d41d8cd98f00b204e9800998ecf8427e", "edb907361219fb8d50279eabab0b83b1", "96b28cb64415a6ac268af05fd80ee60e",
  "9b403969bc1b6c01409be527b2e1ceca", "632bc39dce8f130d48b6c366e5ce30e1", "2c09810034691856d2d887c9cf9b7e8d",
  "48d6f3589224de571b084b68a8938a08", "620555e10c88415113a0a2fdfbd78c3c", "a977b08a949c5f3a6522dd02d7d7dcf7",
  "6c693da6dfb510aeb755b88d6cf30848", "2a4c997ddd0e6ddb9685bab7c20bd27b", "3eb7d9174fed40ad51ef92eec0312b3e",
  "0c88b2a1f38025a33c1a2ce2536aabb5", "84309833ee5fee32aad20266307fdb2a", "01474c0199efaa5c85f57eb04f020187",
  "c84a9b3bad856b632a109b6f81e6b302", "e3c62713b94df7db70bff846ff4676c6", "a85f40c98f062a2331a4f4a16445ef0d",
  "44997b325d0f1066ed31cb4eaa8907fe", "7bf8c2e6f4225ae25521ed736ffda4c6", "8bcb72d1680d1e58c1b2a1f7bd24d82b",
  "fbfba8fb734aa9febfb2eba150da7f47", "053c8ce4d0d6335301762b900f627b35", "d7231cf940887e444f40285360ff88ed",
  "49e36e64f13b6f207369bd0f1b66c4f2", "d41d8cd98f00b204e9800998ecf8427e", "6b31bdfa7f9bfece263381ffa91bd6a9",
  "7a04d64578eac2fb5756cc5cde591fe6", "73acf5d80df2423ecee7c6437bdbffcb", "45b67c0471031a7d8f6703885dd6312f",
  "82a776e6ac5e2954e192b548c086b78f", "c5b11322312909c1f37e04344c9d6c04", "c54b44728c008f234bcc766a67fe3264",
  "18cb4a0076318e584a89966eb9c75bb3", "a5443eb6d1dfbfe9e3152db91d6c473f", "fa3dd38706a47aa40da1a396da5d6f29",
  "59a55a349d67130965d4b147a248fc6b", "92594f5ed84354d39fac333a0fe902b8", "54a7775d7fdaacfbe9171e46ba13e928",
  "4e05b052df95170fcbab2dc1612c006a", "f0f38d525f0ad6261948459f9742eeb0", "d41d8cd98f00b204e9800998ecf8427e",
  "518ed29525738cebdac49c49e60ea9d3", "137e6bd366f8bfb19504a9d3f6cd81f6", "5f571110ac814e06320a2e77bbc70451",
  "84309833ee5fee32aad20266307fdb2a", "01474c0199efaa5c85f57eb04f020187", "c84a9b3bad856b632a109b6f81e6b302",
  "e3c62713b94df7db70bff846ff4676c6", "a85f40c98f062a2331a4f4a16445ef0d", "44997b325d0f1066ed31cb4eaa8907fe",
  "7bf8c2e6f4225ae25521ed736ffda4c6", "8bcb72d1680d1e58c1b2a1f7bd24d82b", "fbfba8fb734aa9febfb2eba150da7f47",
  "053c8ce4d0d6335301762b900f627b35", "d7231cf940887e444f40285360ff88ed", "49e36e64f13b6f207369bd0f1b66c4f2",
  "d41d8cd98f00b204e9800998ecf8427e", "6b31bdfa7f9bfece263381ffa91bd6a9", "7a04d64578eac2fb5756cc5cde591fe6",
  "73acf5d80df2423ecee7c6437bdbffcb", "45b67c0471031a7d8f6703885dd6312f", "82a776e6ac5e2954e192b548c086b78f",
  "c5b11322312909c1f37e04344c9d6c04", "c54b44728c008f234bcc766a67fe3264", "18cb4a0076318e584a89966eb9c75bb3",
  "a5443eb6d1dfbfe9e3152db91d6c473f", "fa3dd38706a47aa40da1a396da5d6f29", "59a55a349d67130965d4b147a248fc6b",
  "92594f5ed84354d39fac333a0fe902b8", "54a7775d7fdaacfbe9171e46ba13e928", "4e05b052df95170fcbab2dc1612c006a",
  "f0f38d525f0ad6261948459f9742eeb0", "d41d8cd98f00b204e9800998ecf8427e", "518ed29525738cebdac49c49e60ea9d3",
  "137e6bd366f8bfb19504a9d3f6cd81f6", "5f571110ac814e06320a2e77bbc70451", "84309833ee5fee32aad20266307fdb2a",
  "01474c0199efaa5c85f57eb04f020187", "c84a9b3bad856b632a109b6f81e6b302", "e3c62713b94df7db70bff846ff4676c6",
  "a85f40c98f062a2331a4f4a16445ef0d", "44997b325d0f1066ed31cb4eaa8907fe",
]

///|
test "RFC 1321 appendix A.5 vectors match Python hashlib and core md5" {
  assert_eq(t_rfc_msgs.length(), 7)
  assert_eq(t_rfc_hex.length(), 7)
  for i in 0..<t_rfc_msgs.length() {
    let m = t_rfc_msgs[i]
    let want = t_hex_bytes(t_rfc_hex[i])
    assert_eq(want.length(), 16)
    let d_default = @md5.hash(m)
    let ds = @md5.hash(m, simd=false)
    let dv = @md5.hash(m, simd=true)
    assert_eq(ds, want)
    assert_eq(dv, want)
    assert_eq(d_default, want)
    assert_eq(@core_md5.sum(m), want)
    assert_false(physical_equal(ds, dv))
    assert_false(physical_equal(dv, m))
  }
  // Classic non-RFC string + UTF-8 and binary byte-range vectors.
  assert_eq(t_extra_msgs.length(), t_extra_hex.length())
  for i in 0..<t_extra_msgs.length() {
    let m = t_extra_msgs[i]
    let want = t_hex_bytes(t_extra_hex[i])
    assert_eq(@md5.hash(m, simd=false), want)
    assert_eq(@md5.hash(m, simd=true), want)
    assert_eq(@core_md5.sum(m), want)
  }
}

///|
test "exhaustive lengths 0..300 at 8 view offsets match Python hashlib with canaries" {
  assert_eq(t_sweep_expected.length(), 301)
  let pat = t_pattern_bytes(320, 7)
  let offsets = [0, 1, 2, 3, 7, 15, 16, 31]
  for off in offsets {
    let total = off + 320 + 8
    let fa = FixedArray::make(total, b'\xAA')
    fa.blit_from_bytes(off, pat, 0, 320)
    let before : Array[Byte] = []
    for i in 0..<total {
      before.push(fa[i])
    }
    let backing = fa.unsafe_reinterpret_as_bytes()
    for n in 0..<=300 {
      let view = backing[off:off + n]
      assert_eq(view.length(), n)
      assert_eq(view.start_offset(), off)
      let want = t_hex_bytes(t_sweep_expected[n])
      let ds = @md5.hash(view, simd=false)
      let dv = @md5.hash(view, simd=true)
      assert_eq(ds.length(), 16)
      assert_eq(ds, want)
      assert_eq(dv, want)
      assert_eq(@core_md5.sum(view), want)
    }
    // Caller backing (including sentinel canaries around the view window) untouched.
    for i in 0..<total {
      assert_eq(fa[i], before[i])
    }
    for i in 0..<off {
      assert_eq(fa[i], b'\xAA')
    }
  }
}

///|
test "explicit padding boundaries 55/56/57/63/64/65/119/120/121 match core md5" {
  let backing = t_pattern_bytes(256, 99)
  let bounds = [
    0, 1, 2, 3, 54, 55, 56, 57, 58, 62, 63, 64, 65, 66, 118, 119, 120, 121, 127,
    128, 129,
  ]
  for n in bounds {
    for off in [0, 1, 3, 7, 15, 31] {
      let view = backing[off:off + n]
      let want = @core_md5.sum(view)
      assert_eq(@md5.hash(view, simd=false), want)
      assert_eq(@md5.hash(view, simd=true), want)
    }
  }
}

///|
test "large 4K/64K/1MiB vectors and million-a match Python hashlib and streaming" {
  assert_eq(t_large_lengths.length(), t_large_expected.length())
  for i in 0..<t_large_lengths.length() {
    let ln = t_large_lengths[i]
    let msg = if ln == -1 {
      let fa = FixedArray::make(1000000, b'a')
      fa.unsafe_reinterpret_as_bytes()
    } else {
      t_pattern_bytes(ln, 11)
    }
    let want = t_hex_bytes(t_large_expected[i])
    assert_eq(msg.length(), if ln == -1 { 1000000 } else { ln })
    assert_eq(@md5.hash(msg, simd=false), want)
    assert_eq(@md5.hash(msg, simd=true), want)
    assert_eq(@core_md5.sum(msg), want)
    // Unaligned subview at offset 1 over a 1-byte prefix.
    let padded = FixedArray::make(msg.length() + 2, b'\xEE')
    padded.blit_from_bytes(1, msg, 0, msg.length())
    let pv = padded.unsafe_reinterpret_as_bytes()[1:msg.length() + 1]
    assert_eq(@md5.hash(pv, simd=true), want)
    assert_eq(pv[0], msg[0])
    // Streaming with uneven chunks including 0-byte writes.
    for simd in [false, true] {
      let h = @md5.Hasher::new(simd~)
      let full = pv
      let mut pos = 0
      let chunk_steps = [1, 55, 56, 63, 64, 65, 4097, 65537, 131071]
      let mut ci = 0
      while pos < full.length() {
        h.write(full[pos:pos])
        let step = chunk_steps[ci % chunk_steps.length()]
        let left = full.length() - pos
        let take = if step < left { step } else { left }
        h.write(full[pos:pos + take])
        pos += take
        ci += 1
        if ci % 7 == 0 {
          let partial = h.digest()
          assert_eq(partial, @core_md5.sum(full[:pos]))
          assert_eq(h.digest(), partial)
        }
      }
      assert_eq(h.digest(), want)
    }
    // Batch path on large messages too.
    let views : Array[BytesView] = [pv, msg[0:0], msg]
    let bm = @md5.hash_many(views, simd=true)
    assert_eq(bm.length(), 3)
    assert_eq(bm[0], want)
    assert_eq(bm[2], want)
    assert_eq(bm[1], @md5.hash(b"", simd=false))
  }
}

///|
test "hash_many Python-anchored batches cover N mod 4 and varied lengths" {
  assert_eq(t_many_counts.length(), t_many_flat_offsets.length() - 1)
  assert_eq(
    t_many_flat_offsets[t_many_flat_offsets.length() - 1],
    t_many_expected.length(),
  )
  for c in 0..<t_many_counts.length() {
    let count = t_many_counts[c]
    let backing = t_pattern_bytes(1064, c * 31 + 13)
    let snapshot = t_pattern_bytes(1064, c * 31 + 13)
    let views : Array[BytesView] = []
    for j in 0..<count {
      let lj = t_many_len_pool[(c * 7 + j) % t_many_len_pool.length()]
      let oj = (c * 3 + j * 5) % 32
      views.push(backing[oj:oj + lj])
    }
    let rs = @md5.hash_many(views, simd=false)
    let rv = @md5.hash_many(views, simd=true)
    assert_eq(rs.length(), count)
    assert_eq(rv.length(), count)
    for j in 0..<count {
      let want = t_hex_bytes(t_many_expected[t_many_flat_offsets[c] + j])
      assert_eq(want.length(), 16)
      assert_eq(rs[j], want)
      assert_eq(rv[j], want)
      assert_eq(@md5.hash(views[j], simd=false), want)
      assert_eq(@core_md5.sum(views[j]), want)
    }
    assert_eq(rs, rv)
    assert_eq(backing, snapshot)
  }
}
