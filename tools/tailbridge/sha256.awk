# SHA-256 using only POSIX awk arithmetic. Input: od -An -v -tu1 FILE.
# All intermediate integers are <2^36 and exact in IEEE double arithmetic.
function xor8(a,b, r,p,i) {
    r=0;p=1
    for(i=0;i<8;i++){if(a%2!=b%2)r+=p;a=int(a/2);b=int(b/2);p*=2}
    return r
}
function xor32(a,b, r,p,i) {
    r=0;p=1
    for(i=0;i<4;i++){r+=X[a%256,b%256]*p;a=int(a/256);b=int(b/256);p*=256}
    return r
}
function and32(a,b){return (a+b-xor32(a,b))/2}
function rr(a,n){return int(a/P[n])+(a%P[n])*P[32-n]}
function hexdec(s, r,i){r=0;for(i=1;i<=length(s);i++)r=r*16+index("0123456789abcdef",substr(s,i,1))-1;return r}
function block( i,a,b,c,d,e,f,g,h,s0,s1,t1,t2,ab) {
    for(i=0;i<16;i++)W[i]=B[i*4]*16777216+B[i*4+1]*65536+B[i*4+2]*256+B[i*4+3]
    for(i=16;i<64;i++){
        s0=xor32(xor32(rr(W[i-15],7),rr(W[i-15],18)),int(W[i-15]/8))
        s1=xor32(xor32(rr(W[i-2],17),rr(W[i-2],19)),int(W[i-2]/1024))
        W[i]=(W[i-16]+s0+W[i-7]+s1)%M
    }
    a=H[0];b=H[1];c=H[2];d=H[3];e=H[4];f=H[5];g=H[6];h=H[7]
    for(i=0;i<64;i++){
        s1=xor32(xor32(rr(e,6),rr(e,11)),rr(e,25))
        t1=(h+s1+xor32(g,and32(e,xor32(f,g)))+K[i]+W[i])%M
        s0=xor32(xor32(rr(a,2),rr(a,13)),rr(a,22));ab=xor32(a,b)
        t2=(s0+xor32(and32(a,b),and32(c,ab)))%M
        h=g;g=f;f=e;e=(d+t1)%M;d=c;c=b;b=a;a=(t1+t2)%M
    }
    H[0]=(H[0]+a)%M;H[1]=(H[1]+b)%M;H[2]=(H[2]+c)%M;H[3]=(H[3]+d)%M
    H[4]=(H[4]+e)%M;H[5]=(H[5]+f)%M;H[6]=(H[6]+g)%M;H[7]=(H[7]+h)%M
}
function addbyte(v){B[N++]=v;if(N==64){block();N=0}}
BEGIN {
    M=4294967296;P[0]=1;for(i=1;i<=32;i++)P[i]=P[i-1]*2
    for(i=0;i<256;i++)for(j=0;j<256;j++)X[i,j]=xor8(i,j)
    split("6a09e667 bb67ae85 3c6ef372 a54ff53a 510e527f 9b05688c 1f83d9ab 5be0cd19",T," ")
    for(i=0;i<8;i++)H[i]=hexdec(T[i+1])
    split("428a2f98 71374491 b5c0fbcf e9b5dba5 3956c25b 59f111f1 923f82a4 ab1c5ed5 d807aa98 12835b01 243185be 550c7dc3 72be5d74 80deb1fe 9bdc06a7 c19bf174 e49b69c1 efbe4786 0fc19dc6 240ca1cc 2de92c6f 4a7484aa 5cb0a9dc 76f988da 983e5152 a831c66d b00327c8 bf597fc7 c6e00bf3 d5a79147 06ca6351 14292967 27b70a85 2e1b2138 4d2c6dfc 53380d13 650a7354 766a0abb 81c2c92e 92722c85 a2bfe8a1 a81a664b c24b8b70 c76c51a3 d192e819 d6990624 f40e3585 106aa070 19a4c116 1e376c08 2748774c 34b0bcb5 391c0cb3 4ed8aa4a 5b9cca4f 682e6ff3 748f82ee 78a5636f 84c87814 8cc70208 90befffa a4506ceb bef9a3f7 c67178f2",T," ")
    for(i=0;i<64;i++)K[i]=hexdec(T[i+1])
    N=0;TOTAL=0
}
{for(z=1;z<=NF;z++){if($z!~/^[0-9]+$/||$z>255){BAD=1;exit 1};TOTAL++;addbyte($z+0)}}
END {
    if(BAD)exit 1
    HI=int(TOTAL/536870912);LO=(TOTAL*8)%M
    addbyte(128);while(N!=56)addbyte(0)
    for(z=3;z>=0;z--)addbyte(int(HI/P[z*8])%256)
    for(z=3;z>=0;z--)addbyte(int(LO/P[z*8])%256)
    for(z=0;z<8;z++)for(q=3;q>=0;q--)printf "%02x",int(H[z]/P[q*8])%256
    printf "\n"
}
