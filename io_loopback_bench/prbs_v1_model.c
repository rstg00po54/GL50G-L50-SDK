#include <stdio.h>
#include <stdint.h>
#include <inttypes.h>
static uint32_t s=0x7fffffff;
static inline unsigned step(void){unsigned b=s>>30; s=((s<<1)&0x7fffffff)|((s>>30 ^ s>>27)&1);return b;}
int main(void){
 uint64_t prev=0,counts[17]={0},ones=0;
 for(int i=0;i<252;i++)prev=(prev<<1)|step();
 for(uint32_t k=0;k<(1u<<24);k++){
  uint64_t cur=0;
  for(int i=0;i<64;i++)cur=(cur<<1)|step();
  ones+=__builtin_popcountll(cur);
  for(int lag=1;lag<=16;lag++){
   uint64_t older=(cur>>lag)|(prev<<(64-lag));
   counts[lag]+=__builtin_popcountll(cur^older);
  }
  prev=cur;
 }
 printf("ones=%" PRIu64 " zeros=%" PRIu64 "\n",ones,((uint64_t)1<<30)-ones);
 for(int i=1;i<=16;i++)printf("lag%d=%" PRIu64 "\n",i,counts[i]);
}
