# RMUC 2027 场地数据来源与使用说明

本目录的 20 mm 高度场是从 RoboMaster 高校赛务发布的
[《RMU 2027 场地图纸&可移动道具开源》](https://bbs.robomaster.com/article/1970956)所附
`RMUC2027_V1.0.0.stp` 转换得来。转换包含装配坐标变换、三角化、采样与取整，
并舍去了小空腔和最低悬空层以上的几何。原始 STEP 未随仓库或预编译包分发。

发布帖标注 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/)。
本项目在场地派生数据和发布包中保留该来源、署名及许可提示，供非商业仿真研究。
发布帖的许可证提示针对其内容，附件页面没有另列授权条款，本项目不声明额外的附件许可。
如需在其他场景使用或再分发，请以发布方的授权为准。

区域边界根据大疆《RMUC 2027 比赛规则手册 V1.0.0》图 5-23 近似描取，
若干结构的轴线按图 4-5 标注，出生点由仿真选定。手册图像未嵌入场地数据。
详细来源和哈希见 [provenance.json](provenance.json)，尺寸抽样结果见
[extraction_report.json](extraction_report.json)。

发布方将 STEP 定位为参考模型。与规则手册或赛场不一致时，以手册和赛场为准。
