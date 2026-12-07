F1=1;                %信号频率
Fs=10^2;             %采样频率
P1=0;                %信号初始相位
N=10^2;              %采样点数
t=0:1/Fs:(N-1)/Fs;   %采样时刻
ADC=2^7 - 1;         %直流分量
A=2^7;               %信号幅度
%生成方波信号
s=A*sawtooth(2*pi*F1*t + pi*P1/180,0.5) + ADC;
plot(s);             %绘制图形
%创建 DAT 文件
fild = fopen('triangle_wave_100x8.dat','wt');
for i = 1:N
s2(i) = round(s(i));          %对小数四舍五入以取整
if s2(i) <0                   %负 1 强制置零
s2(i) = 0;
end
fprintf(fild, '%X\n',s2(i));    %数据写入
end
fclose(fild);                 % 写完了，关闭文件