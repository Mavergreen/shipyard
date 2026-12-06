# platform: host-agnostic
# spec: tests/policy-fleet-bridge-test.sh and tests/policy-app-package-grants-test.sh -- accepted UTC reports carry real Gregorian dates.
function valid_utc_timestamp(t, y,m,d,h,mi,se,days) {
 if(t!~/^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z$/)return 0
 y=substr(t,1,4)+0;m=substr(t,6,2)+0;d=substr(t,9,2)+0
 h=substr(t,12,2)+0;mi=substr(t,15,2)+0;se=substr(t,18,2)+0
 if(y<1 || m<1 || m>12 || h>23 || mi>59 || se>59)return 0
 days=31;if(m==4 || m==6 || m==9 || m==11)days=30
 if(m==2)days=(y%400==0 || (y%4==0 && y%100!=0))?29:28
 return d>=1 && d<=days
}
