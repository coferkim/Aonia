part of 'modules.dart';

final Map<NeteaseEndpoint, ModuleHandler> generatedModules = {
  NeteaseEndpoint.activateInitProfile: _activateInitProfile,
  NeteaseEndpoint.adGet: _adGet,
  NeteaseEndpoint.adListeningRights: _adListeningRights,
  NeteaseEndpoint.aidjContentRcmd: _aidjContentRcmd,
  NeteaseEndpoint.album: _album,
  NeteaseEndpoint.albumDetail: _albumDetail,
  NeteaseEndpoint.albumDetailDynamic: _albumDetailDynamic,
  NeteaseEndpoint.albumList: _albumList,
  NeteaseEndpoint.albumListStyle: _albumListStyle,
  NeteaseEndpoint.albumNew: _albumNew,
  NeteaseEndpoint.albumNewest: _albumNewest,
  NeteaseEndpoint.albumPrivilege: _albumPrivilege,
  NeteaseEndpoint.albumSongsaleboard: _albumSongsaleboard,
  NeteaseEndpoint.albumSub: _albumSub,
  NeteaseEndpoint.albumSublist: _albumSublist,
  NeteaseEndpoint.artistAlbum: _artistAlbum,
  NeteaseEndpoint.artistDesc: _artistDesc,
  NeteaseEndpoint.artistDetail: _artistDetail,
  NeteaseEndpoint.artistDetailDynamic: _artistDetailDynamic,
  NeteaseEndpoint.artistFans: _artistFans,
  NeteaseEndpoint.artistFollowCount: _artistFollowCount,
  NeteaseEndpoint.artistList: _artistList,
  NeteaseEndpoint.artistMv: _artistMv,
  NeteaseEndpoint.artistNewMv: _artistNewMv,
  NeteaseEndpoint.artistNewSong: _artistNewSong,
  NeteaseEndpoint.artistNewSongMvListV2: _artistNewSongMvListV2,
  NeteaseEndpoint.artistNewSongPlayall: _artistNewSongPlayall,
  NeteaseEndpoint.artistSongs: _artistSongs,
  NeteaseEndpoint.artistSub: _artistSub,
  NeteaseEndpoint.artistSublist: _artistSublist,
  NeteaseEndpoint.artistTopSong: _artistTopSong,
  NeteaseEndpoint.artistVideo: _artistVideo,
  NeteaseEndpoint.artists: _artists,
  NeteaseEndpoint.banner: _banner,
  NeteaseEndpoint.bannerV3: _bannerV3,
  NeteaseEndpoint.broadcastCategoryRegionGet: _broadcastCategoryRegionGet,
  NeteaseEndpoint.broadcastChannelCollectList: _broadcastChannelCollectList,
  NeteaseEndpoint.broadcastChannelCurrentinfo: _broadcastChannelCurrentinfo,
  NeteaseEndpoint.broadcastChannelList: _broadcastChannelList,
  NeteaseEndpoint.broadcastSub: _broadcastSub,
  NeteaseEndpoint.calendar: _calendar,
  NeteaseEndpoint.captchaSafeSent: _captchaSafeSent,
  NeteaseEndpoint.captchaSent: _captchaSent,
  NeteaseEndpoint.captchaSentV1: _captchaSentV1,
  NeteaseEndpoint.captchaVerify: _captchaVerify,
  NeteaseEndpoint.cellphoneExistenceCheck: _cellphoneExistenceCheck,
  NeteaseEndpoint.chartDetail: _chartDetail,
  NeteaseEndpoint.chartSongDetail: _chartSongDetail,
  NeteaseEndpoint.cloudImport: _cloudImport,
  NeteaseEndpoint.cloudLyricGet: _cloudLyricGet,
  NeteaseEndpoint.cloudMatch: _cloudMatch,
  NeteaseEndpoint.cloudUploadComplete: _cloudUploadComplete,
  NeteaseEndpoint.cloudsearch: _cloudsearch,
  NeteaseEndpoint.comment: _comment,
  NeteaseEndpoint.commentAdd: _commentAdd,
  NeteaseEndpoint.commentAlbum: _commentAlbum,
  NeteaseEndpoint.commentDefaultText: _commentDefaultText,
  NeteaseEndpoint.commentDelete: _commentDelete,
  NeteaseEndpoint.commentDj: _commentDj,
  NeteaseEndpoint.commentEvent: _commentEvent,
  NeteaseEndpoint.commentFloor: _commentFloor,
  NeteaseEndpoint.commentHot: _commentHot,
  NeteaseEndpoint.commentHotwallSquareInfo: _commentHotwallSquareInfo,
  NeteaseEndpoint.commentHugList: _commentHugList,
  NeteaseEndpoint.commentInfoList: _commentInfoList,
  NeteaseEndpoint.commentLike: _commentLike,
  NeteaseEndpoint.commentMusic: _commentMusic,
  NeteaseEndpoint.commentMv: _commentMv,
  NeteaseEndpoint.commentNew: _commentNew,
  NeteaseEndpoint.commentPlaylist: _commentPlaylist,
  NeteaseEndpoint.commentReply: _commentReply,
  NeteaseEndpoint.commentReport: _commentReport,
  NeteaseEndpoint.commentVideo: _commentVideo,
  NeteaseEndpoint.countriesCodeList: _countriesCodeList,
  NeteaseEndpoint.creatorAuthinfoGet: _creatorAuthinfoGet,
  NeteaseEndpoint.dailySignin: _dailySignin,
  NeteaseEndpoint.deviceKickoff: _deviceKickoff,
  NeteaseEndpoint.deviceList: _deviceList,
  NeteaseEndpoint.deviceinfoCenterUpload: _deviceinfoCenterUpload,
  NeteaseEndpoint.digitalAlbumDetail: _digitalAlbumDetail,
  NeteaseEndpoint.digitalAlbumOrdering: _digitalAlbumOrdering,
  NeteaseEndpoint.digitalAlbumPurchased: _digitalAlbumPurchased,
  NeteaseEndpoint.digitalAlbumSales: _digitalAlbumSales,
  NeteaseEndpoint.dislikeList: _dislikeList,
  NeteaseEndpoint.djRadioTop: _djRadioTop,
  NeteaseEndpoint.djBanner: _djBanner,
  NeteaseEndpoint.djCategoryExcludehot: _djCategoryExcludehot,
  NeteaseEndpoint.djCategoryList: _djCategoryList,
  NeteaseEndpoint.djCategoryRecommend: _djCategoryRecommend,
  NeteaseEndpoint.djCatelist: _djCatelist,
  NeteaseEndpoint.djDetail: _djDetail,
  NeteaseEndpoint.djDifmAllStyleChannel: _djDifmAllStyleChannel,
  NeteaseEndpoint.djDifmChannelSubscribe: _djDifmChannelSubscribe,
  NeteaseEndpoint.djDifmChannelUnsubscribe: _djDifmChannelUnsubscribe,
  NeteaseEndpoint.djDifmPlayingTracksList: _djDifmPlayingTracksList,
  NeteaseEndpoint.djDifmSubscribeChannelsGet: _djDifmSubscribeChannelsGet,
  NeteaseEndpoint.djHot: _djHot,
  NeteaseEndpoint.djPaygift: _djPaygift,
  NeteaseEndpoint.djPersonalizeRecommend: _djPersonalizeRecommend,
  NeteaseEndpoint.djProgram: _djProgram,
  NeteaseEndpoint.djProgramDetail: _djProgramDetail,
  NeteaseEndpoint.djProgramToplist: _djProgramToplist,
  NeteaseEndpoint.djProgramToplistHours: _djProgramToplistHours,
  NeteaseEndpoint.djRadioHot: _djRadioHot,
  NeteaseEndpoint.djRecommend: _djRecommend,
  NeteaseEndpoint.djRecommendType: _djRecommendType,
  NeteaseEndpoint.djSub: _djSub,
  NeteaseEndpoint.djSublist: _djSublist,
  NeteaseEndpoint.djSubscriber: _djSubscriber,
  NeteaseEndpoint.djTodayPerfered: _djTodayPerfered,
  NeteaseEndpoint.djToplist: _djToplist,
  NeteaseEndpoint.djToplistHours: _djToplistHours,
  NeteaseEndpoint.djToplistNewcomer: _djToplistNewcomer,
  NeteaseEndpoint.djToplistPay: _djToplistPay,
  NeteaseEndpoint.djToplistPopular: _djToplistPopular,
  NeteaseEndpoint.event: _event,
  NeteaseEndpoint.eventDel: _eventDel,
  NeteaseEndpoint.eventForward: _eventForward,
  NeteaseEndpoint.eventPrivacy: _eventPrivacy,
  NeteaseEndpoint.eventSearch: _eventSearch,
  NeteaseEndpoint.fansGroupDetail: _fansGroupDetail,
  NeteaseEndpoint.fansGroupFeedRecommend: _fansGroupFeedRecommend,
  NeteaseEndpoint.fansGroupUserGroupDetail: _fansGroupUserGroupDetail,
  NeteaseEndpoint.fansGroupUserGroups: _fansGroupUserGroups,
  NeteaseEndpoint.fanscenterBasicinfoAgeGet: _fanscenterBasicinfoAgeGet,
  NeteaseEndpoint.fanscenterBasicinfoGenderGet: _fanscenterBasicinfoGenderGet,
  NeteaseEndpoint.fanscenterBasicinfoProvinceGet:
      _fanscenterBasicinfoProvinceGet,
  NeteaseEndpoint.fanscenterOverviewGet: _fanscenterOverviewGet,
  NeteaseEndpoint.fanscenterTrendList: _fanscenterTrendList,
  NeteaseEndpoint.fmTrash: _fmTrash,
  NeteaseEndpoint.follow: _follow,
  NeteaseEndpoint.getUserids: _getUserids,
  NeteaseEndpoint.historyRecommendSongs: _historyRecommendSongs,
  NeteaseEndpoint.historyRecommendSongsDetail: _historyRecommendSongsDetail,
  NeteaseEndpoint.homepageBlockPage: _homepageBlockPage,
  NeteaseEndpoint.homepageDragonBall: _homepageDragonBall,
  NeteaseEndpoint.hotTopic: _hotTopic,
  NeteaseEndpoint.hugComment: _hugComment,
  NeteaseEndpoint.lbsCityCode: _lbsCityCode,
  NeteaseEndpoint.like: _like,
  NeteaseEndpoint.likeV1: _likeV1,
  NeteaseEndpoint.likelist: _likelist,
  NeteaseEndpoint.listenDataRealtimeReport: _listenDataRealtimeReport,
  NeteaseEndpoint.listenDataReport: _listenDataReport,
  NeteaseEndpoint.listenDataSongPlayRank: _listenDataSongPlayRank,
  NeteaseEndpoint.listenDataTodaySong: _listenDataTodaySong,
  NeteaseEndpoint.listenDataTotal: _listenDataTotal,
  NeteaseEndpoint.listenDataYearReport: _listenDataYearReport,
  NeteaseEndpoint.listentogetherAccept: _listentogetherAccept,
  NeteaseEndpoint.listentogetherEnd: _listentogetherEnd,
  NeteaseEndpoint.listentogetherHeatbeat: _listentogetherHeatbeat,
  NeteaseEndpoint.listentogetherPlayCommand: _listentogetherPlayCommand,
  NeteaseEndpoint.listentogetherRoomCheck: _listentogetherRoomCheck,
  NeteaseEndpoint.listentogetherRoomCreate: _listentogetherRoomCreate,
  NeteaseEndpoint.listentogetherStatus: _listentogetherStatus,
  NeteaseEndpoint.listentogetherSyncListCommand: _listentogetherSyncListCommand,
  NeteaseEndpoint.listentogetherSyncPlaylistGet: _listentogetherSyncPlaylistGet,
  NeteaseEndpoint.login: _login,
  NeteaseEndpoint.loginCellphone: _loginCellphone,
  NeteaseEndpoint.loginQrKey: _loginQrKey,
  NeteaseEndpoint.loginRefresh: _loginRefresh,
  NeteaseEndpoint.loginStatus: _loginStatus,
  NeteaseEndpoint.logout: _logout,
  NeteaseEndpoint.lyric: _lyric,
  NeteaseEndpoint.lyricNew: _lyricNew,
  NeteaseEndpoint.middlePlayDoLottery: _middlePlayDoLottery,
  NeteaseEndpoint.middlePlayLotteryRemainChance: _middlePlayLotteryRemainChance,
  NeteaseEndpoint.mlogMusicRcmd: _mlogMusicRcmd,
  NeteaseEndpoint.mlogMycollect: _mlogMycollect,
  NeteaseEndpoint.mlogToVideo: _mlogToVideo,
  NeteaseEndpoint.mlogUrl: _mlogUrl,
  NeteaseEndpoint.msgComments: _msgComments,
  NeteaseEndpoint.msgForwards: _msgForwards,
  NeteaseEndpoint.msgNotices: _msgNotices,
  NeteaseEndpoint.msgPrivate: _msgPrivate,
  NeteaseEndpoint.msgPrivateHistory: _msgPrivateHistory,
  NeteaseEndpoint.msgRecentcontact: _msgRecentcontact,
  NeteaseEndpoint.musicFirstListenInfo: _musicFirstListenInfo,
  NeteaseEndpoint.musicianCloudbean: _musicianCloudbean,
  NeteaseEndpoint.musicianCloudbeanObtain: _musicianCloudbeanObtain,
  NeteaseEndpoint.musicianDataOverview: _musicianDataOverview,
  NeteaseEndpoint.musicianPlayTrend: _musicianPlayTrend,
  NeteaseEndpoint.musicianSign: _musicianSign,
  NeteaseEndpoint.musicianTasks: _musicianTasks,
  NeteaseEndpoint.musicianTasksNew: _musicianTasksNew,
  NeteaseEndpoint.musicianVipTasks: _musicianVipTasks,
  NeteaseEndpoint.mvAll: _mvAll,
  NeteaseEndpoint.mvDetail: _mvDetail,
  NeteaseEndpoint.mvDetailInfo: _mvDetailInfo,
  NeteaseEndpoint.mvExclusiveRcmd: _mvExclusiveRcmd,
  NeteaseEndpoint.mvFirst: _mvFirst,
  NeteaseEndpoint.mvSub: _mvSub,
  NeteaseEndpoint.mvSublist: _mvSublist,
  NeteaseEndpoint.mvUrl: _mvUrl,
  NeteaseEndpoint.nicknameCheck: _nicknameCheck,
  NeteaseEndpoint.personalFm: _personalFm,
  NeteaseEndpoint.personalFmMode: _personalFmMode,
  NeteaseEndpoint.personalized: _personalized,
  NeteaseEndpoint.personalizedDjprogram: _personalizedDjprogram,
  NeteaseEndpoint.personalizedMv: _personalizedMv,
  NeteaseEndpoint.personalizedNewsong: _personalizedNewsong,
  NeteaseEndpoint.personalizedPrivatecontent: _personalizedPrivatecontent,
  NeteaseEndpoint.personalizedPrivatecontentList:
      _personalizedPrivatecontentList,
  NeteaseEndpoint.plCount: _plCount,
  NeteaseEndpoint.playlistCategoryList: _playlistCategoryList,
  NeteaseEndpoint.playlistCatlist: _playlistCatlist,
  NeteaseEndpoint.playlistCreate: _playlistCreate,
  NeteaseEndpoint.playlistDelete: _playlistDelete,
  NeteaseEndpoint.playlistDescUpdate: _playlistDescUpdate,
  NeteaseEndpoint.playlistDetail: _playlistDetail,
  NeteaseEndpoint.playlistDetailDynamic: _playlistDetailDynamic,
  NeteaseEndpoint.playlistDetailRcmdGet: _playlistDetailRcmdGet,
  NeteaseEndpoint.playlistHighqualityTags: _playlistHighqualityTags,
  NeteaseEndpoint.playlistHot: _playlistHot,
  NeteaseEndpoint.playlistImportNameTaskCreate: _playlistImportNameTaskCreate,
  NeteaseEndpoint.playlistImportTaskStatus: _playlistImportTaskStatus,
  NeteaseEndpoint.playlistMylike: _playlistMylike,
  NeteaseEndpoint.playlistNameUpdate: _playlistNameUpdate,
  NeteaseEndpoint.playlistOrderUpdate: _playlistOrderUpdate,
  NeteaseEndpoint.playlistPrivacy: _playlistPrivacy,
  NeteaseEndpoint.playlistSubscribe: _playlistSubscribe,
  NeteaseEndpoint.playlistSubscribers: _playlistSubscribers,
  NeteaseEndpoint.playlistTagsUpdate: _playlistTagsUpdate,
  NeteaseEndpoint.playlistTrackAdd: _playlistTrackAdd,
  NeteaseEndpoint.playlistTrackDelete: _playlistTrackDelete,
  NeteaseEndpoint.playlistUpdate: _playlistUpdate,
  NeteaseEndpoint.playlistUpdatePlaycount: _playlistUpdatePlaycount,
  NeteaseEndpoint.playlistVideoRecent: _playlistVideoRecent,
  NeteaseEndpoint.playmodeIntelligenceList: _playmodeIntelligenceList,
  NeteaseEndpoint.playmodeSongVector: _playmodeSongVector,
  NeteaseEndpoint.programRecommend: _programRecommend,
  NeteaseEndpoint.radioSportGet: _radioSportGet,
  NeteaseEndpoint.rebind: _rebind,
  NeteaseEndpoint.recentListenList: _recentListenList,
  NeteaseEndpoint.recommendCategoryConfigs: _recommendCategoryConfigs,
  NeteaseEndpoint.recommendCategorySet: _recommendCategorySet,
  NeteaseEndpoint.recommendCategorySongs: _recommendCategorySongs,
  NeteaseEndpoint.recommendResource: _recommendResource,
  NeteaseEndpoint.recommendSongs: _recommendSongs,
  NeteaseEndpoint.recommendSongsDislike: _recommendSongsDislike,
  NeteaseEndpoint.recommendSongsV1: _recommendSongsV1,
  NeteaseEndpoint.recordRecentAlbum: _recordRecentAlbum,
  NeteaseEndpoint.recordRecentDj: _recordRecentDj,
  NeteaseEndpoint.recordRecentPlaylist: _recordRecentPlaylist,
  NeteaseEndpoint.recordRecentSong: _recordRecentSong,
  NeteaseEndpoint.recordRecentVideo: _recordRecentVideo,
  NeteaseEndpoint.recordRecentVoice: _recordRecentVoice,
  NeteaseEndpoint.registerCellphone: _registerCellphone,
  NeteaseEndpoint.relatedAllvideo: _relatedAllvideo,
  NeteaseEndpoint.relayPlayStateSubmit: _relayPlayStateSubmit,
  NeteaseEndpoint.repUgcActivityCollect: _repUgcActivityCollect,
  NeteaseEndpoint.repUgcActivityGet: _repUgcActivityGet,
  NeteaseEndpoint.repUgcExamInfoGet: _repUgcExamInfoGet,
  NeteaseEndpoint.repUgcExamQuestionSingleGet: _repUgcExamQuestionSingleGet,
  NeteaseEndpoint.repUgcExamResultGet: _repUgcExamResultGet,
  NeteaseEndpoint.repUgcExamStart: _repUgcExamStart,
  NeteaseEndpoint.repUgcExamSubmit: _repUgcExamSubmit,
  NeteaseEndpoint.repUgcUserCollectVip: _repUgcUserCollectVip,
  NeteaseEndpoint.repUgcUserGet: _repUgcUserGet,
  NeteaseEndpoint.repUgcUserSign: _repUgcUserSign,
  NeteaseEndpoint.repUgcUserVip: _repUgcUserVip,
  NeteaseEndpoint.resourceLike: _resourceLike,
  NeteaseEndpoint.satiResourceList: _satiResourceList,
  NeteaseEndpoint.satiResourceListMore: _satiResourceListMore,
  NeteaseEndpoint.satiResourceSub: _satiResourceSub,
  NeteaseEndpoint.satiResourceSubList: _satiResourceSubList,
  NeteaseEndpoint.satiTagList: _satiTagList,
  NeteaseEndpoint.satiTimesceneResourcesGet: _satiTimesceneResourcesGet,
  NeteaseEndpoint.search: _search,
  NeteaseEndpoint.searchDefault: _searchDefault,
  NeteaseEndpoint.searchHot: _searchHot,
  NeteaseEndpoint.searchHotDetail: _searchHotDetail,
  NeteaseEndpoint.searchLyric: _searchLyric,
  NeteaseEndpoint.searchMatch: _searchMatch,
  NeteaseEndpoint.searchMultimatch: _searchMultimatch,
  NeteaseEndpoint.searchSongListPage: _searchSongListPage,
  NeteaseEndpoint.searchSuggest: _searchSuggest,
  NeteaseEndpoint.searchSuggestMobile: _searchSuggestMobile,
  NeteaseEndpoint.searchSuggestPc: _searchSuggestPc,
  NeteaseEndpoint.sendAlbum: _sendAlbum,
  NeteaseEndpoint.sendPlaylist: _sendPlaylist,
  NeteaseEndpoint.sendSong: _sendSong,
  NeteaseEndpoint.sendText: _sendText,
  NeteaseEndpoint.setting: _setting,
  NeteaseEndpoint.shareResource: _shareResource,
  NeteaseEndpoint.sheetList: _sheetList,
  NeteaseEndpoint.sheetPreview: _sheetPreview,
  NeteaseEndpoint.signHappyInfo: _signHappyInfo,
  NeteaseEndpoint.signinProgress: _signinProgress,
  NeteaseEndpoint.simiArtist: _simiArtist,
  NeteaseEndpoint.simiMv: _simiMv,
  NeteaseEndpoint.simiPlaylist: _simiPlaylist,
  NeteaseEndpoint.simiSong: _simiSong,
  NeteaseEndpoint.simiUser: _simiUser,
  NeteaseEndpoint.songChorus: _songChorus,
  NeteaseEndpoint.songCloudDownload: _songCloudDownload,
  NeteaseEndpoint.songCopyrightRcmd: _songCopyrightRcmd,
  NeteaseEndpoint.songCreators: _songCreators,
  NeteaseEndpoint.songDetail: _songDetail,
  NeteaseEndpoint.songDownlist: _songDownlist,
  NeteaseEndpoint.songDownloadUrl: _songDownloadUrl,
  NeteaseEndpoint.songDownloadUrlV1: _songDownloadUrlV1,
  NeteaseEndpoint.songDynamicCover: _songDynamicCover,
  NeteaseEndpoint.songLike: _songLike,
  NeteaseEndpoint.songLikeCheck: _songLikeCheck,
  NeteaseEndpoint.songLyricsMark: _songLyricsMark,
  NeteaseEndpoint.songLyricsMarkAdd: _songLyricsMarkAdd,
  NeteaseEndpoint.songLyricsMarkDel: _songLyricsMarkDel,
  NeteaseEndpoint.songLyricsMarkUserPage: _songLyricsMarkUserPage,
  NeteaseEndpoint.songMonthdownlist: _songMonthdownlist,
  NeteaseEndpoint.songMusicDetail: _songMusicDetail,
  NeteaseEndpoint.songOrderUpdate: _songOrderUpdate,
  NeteaseEndpoint.songPurchased: _songPurchased,
  NeteaseEndpoint.songRedCount: _songRedCount,
  NeteaseEndpoint.songSimiGet: _songSimiGet,
  NeteaseEndpoint.songSingledownlist: _songSingledownlist,
  NeteaseEndpoint.songUrlNcmget: _songUrlNcmget,
  NeteaseEndpoint.songWikiInfo: _songWikiInfo,
  NeteaseEndpoint.songWikiSummary: _songWikiSummary,
  NeteaseEndpoint.starpickCommentsSummary: _starpickCommentsSummary,
  NeteaseEndpoint.styleAlbum: _styleAlbum,
  NeteaseEndpoint.styleArtist: _styleArtist,
  NeteaseEndpoint.styleDetail: _styleDetail,
  NeteaseEndpoint.styleList: _styleList,
  NeteaseEndpoint.stylePlaylist: _stylePlaylist,
  NeteaseEndpoint.stylePreference: _stylePreference,
  NeteaseEndpoint.styleSong: _styleSong,
  NeteaseEndpoint.summaryAnnual: _summaryAnnual,
  NeteaseEndpoint.thinktankAuditResourceDetail: _thinktankAuditResourceDetail,
  NeteaseEndpoint.thinktankAuditResourceUpdate: _thinktankAuditResourceUpdate,
  NeteaseEndpoint.thresholdDetailGet: _thresholdDetailGet,
  NeteaseEndpoint.topAlbum: _topAlbum,
  NeteaseEndpoint.topArtists: _topArtists,
  NeteaseEndpoint.topList: _topList,
  NeteaseEndpoint.topMv: _topMv,
  NeteaseEndpoint.topPlaylist: _topPlaylist,
  NeteaseEndpoint.topPlaylistHighquality: _topPlaylistHighquality,
  NeteaseEndpoint.topSong: _topSong,
  NeteaseEndpoint.topicDetail: _topicDetail,
  NeteaseEndpoint.topicDetailEventHot: _topicDetailEventHot,
  NeteaseEndpoint.topicSublist: _topicSublist,
  NeteaseEndpoint.toplist: _toplist,
  NeteaseEndpoint.toplistArtist: _toplistArtist,
  NeteaseEndpoint.toplistDetail: _toplistDetail,
  NeteaseEndpoint.toplistDetailV2: _toplistDetailV2,
  NeteaseEndpoint.ugcAlbumGet: _ugcAlbumGet,
  NeteaseEndpoint.ugcArtistGet: _ugcArtistGet,
  NeteaseEndpoint.ugcArtistSearch: _ugcArtistSearch,
  NeteaseEndpoint.ugcDetail: _ugcDetail,
  NeteaseEndpoint.ugcMvGet: _ugcMvGet,
  NeteaseEndpoint.ugcSongGet: _ugcSongGet,
  NeteaseEndpoint.ugcUserDevote: _ugcUserDevote,
  NeteaseEndpoint.userAccount: _userAccount,
  NeteaseEndpoint.userAudio: _userAudio,
  NeteaseEndpoint.userBinding: _userBinding,
  NeteaseEndpoint.userBindingcellphone: _userBindingcellphone,
  NeteaseEndpoint.userCloud: _userCloud,
  NeteaseEndpoint.userCloudDel: _userCloudDel,
  NeteaseEndpoint.userCloudDetail: _userCloudDetail,
  NeteaseEndpoint.userCommentHistory: _userCommentHistory,
  NeteaseEndpoint.userDetail: _userDetail,
  NeteaseEndpoint.userDetailNew: _userDetailNew,
  NeteaseEndpoint.userDj: _userDj,
  NeteaseEndpoint.userEvent: _userEvent,
  NeteaseEndpoint.userFollowMixed: _userFollowMixed,
  NeteaseEndpoint.userFolloweds: _userFolloweds,
  NeteaseEndpoint.userFollows: _userFollows,
  NeteaseEndpoint.userLevel: _userLevel,
  NeteaseEndpoint.userMedal: _userMedal,
  NeteaseEndpoint.userMutualfollowGet: _userMutualfollowGet,
  NeteaseEndpoint.userPlaylist: _userPlaylist,
  NeteaseEndpoint.userPlaylistCollect: _userPlaylistCollect,
  NeteaseEndpoint.userPlaylistCreate: _userPlaylistCreate,
  NeteaseEndpoint.userRecord: _userRecord,
  NeteaseEndpoint.userReplacephone: _userReplacephone,
  NeteaseEndpoint.userSocialStatus: _userSocialStatus,
  NeteaseEndpoint.userSocialStatusEdit: _userSocialStatusEdit,
  NeteaseEndpoint.userSocialStatusRcmd: _userSocialStatusRcmd,
  NeteaseEndpoint.userSocialStatusSupport: _userSocialStatusSupport,
  NeteaseEndpoint.userSubcount: _userSubcount,
  NeteaseEndpoint.userUpdate: _userUpdate,
  NeteaseEndpoint.verifyQrcodestatus: _verifyQrcodestatus,
  NeteaseEndpoint.videoCategoryList: _videoCategoryList,
  NeteaseEndpoint.videoDetail: _videoDetail,
  NeteaseEndpoint.videoDetailInfo: _videoDetailInfo,
  NeteaseEndpoint.videoGroup: _videoGroup,
  NeteaseEndpoint.videoGroupList: _videoGroupList,
  NeteaseEndpoint.videoSub: _videoSub,
  NeteaseEndpoint.videoTimelineAll: _videoTimelineAll,
  NeteaseEndpoint.videoTimelineRecommend: _videoTimelineRecommend,
  NeteaseEndpoint.videoUrl: _videoUrl,
  NeteaseEndpoint.vipGrowthpoint: _vipGrowthpoint,
  NeteaseEndpoint.vipGrowthpointDetails: _vipGrowthpointDetails,
  NeteaseEndpoint.vipGrowthpointGet: _vipGrowthpointGet,
  NeteaseEndpoint.vipGrowthpointGetall: _vipGrowthpointGetall,
  NeteaseEndpoint.vipInfo: _vipInfo,
  NeteaseEndpoint.vipInfoV2: _vipInfoV2,
  NeteaseEndpoint.vipSign: _vipSign,
  NeteaseEndpoint.vipSignDetail: _vipSignDetail,
  NeteaseEndpoint.vipSignHistory: _vipSignHistory,
  NeteaseEndpoint.vipSignInfo: _vipSignInfo,
  NeteaseEndpoint.vipTasks: _vipTasks,
  NeteaseEndpoint.vipTasksV1: _vipTasksV1,
  NeteaseEndpoint.vipTimemachine: _vipTimemachine,
  NeteaseEndpoint.voiceDelete: _voiceDelete,
  NeteaseEndpoint.voiceDetail: _voiceDetail,
  NeteaseEndpoint.voiceLyric: _voiceLyric,
  NeteaseEndpoint.voicelistDetail: _voicelistDetail,
  NeteaseEndpoint.voicelistList: _voicelistList,
  NeteaseEndpoint.voicelistListSearch: _voicelistListSearch,
  NeteaseEndpoint.voicelistMyCreated: _voicelistMyCreated,
  NeteaseEndpoint.voicelistSearch: _voicelistSearch,
  NeteaseEndpoint.voicelistTrans: _voicelistTrans,
  NeteaseEndpoint.weblog: _weblog,
  NeteaseEndpoint.yunbei: _yunbei,
  NeteaseEndpoint.yunbeiExpense: _yunbeiExpense,
  NeteaseEndpoint.yunbeiInfo: _yunbeiInfo,
  NeteaseEndpoint.yunbeiRcmdSong: _yunbeiRcmdSong,
  NeteaseEndpoint.yunbeiRcmdSongHistory: _yunbeiRcmdSongHistory,
  NeteaseEndpoint.yunbeiReceipt: _yunbeiReceipt,
  NeteaseEndpoint.yunbeiSign: _yunbeiSign,
  NeteaseEndpoint.yunbeiTaskFinish: _yunbeiTaskFinish,
  NeteaseEndpoint.yunbeiTaskFinishV1: _yunbeiTaskFinishV1,
  NeteaseEndpoint.yunbeiTaskListV1: _yunbeiTaskListV1,
  NeteaseEndpoint.yunbeiTaskRecommendSong: _yunbeiTaskRecommendSong,
  NeteaseEndpoint.yunbeiTasks: _yunbeiTasks,
  NeteaseEndpoint.yunbeiTasksTodo: _yunbeiTasksTodo,
  NeteaseEndpoint.yunbeiToday: _yunbeiToday,
};

Future<Json> _activateInitProfile(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"nickname": field(query, "nickname")};
  return context.request(
    "/api/activate/initProfile",
    data,
    requestOptions(query),
  );
}

Future<Json> _adGet(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "type_ids": whenFalsy(field(query, "type_ids"), () => "[\"400002_0\"]"),
  };
  dynamic option = requestOptions(query, "xeapi", "v3");
  dynamic res = (await context.request("/api/ad/get", data, option));
  dynamic raw = field(res, "body");
  dynamic reqId = "";
  try {
    if (truth(field(raw, "ads"))) {
      dynamic ad = field(wireValues(field(raw, "ads")), 0);
      if (truth(field(ad, "adExtMap"))) {
        if (truth((wireType(field(ad, "adExtMap")) == "string"))) {
          try {
            reqId = whenFalsy(
              field(decodeWireJson(field(ad, "adExtMap")), "req_id"),
              () => "",
            );
          } catch (_) {}
        } else {
          reqId = whenFalsy(field(field(ad, "adExtMap"), "req_id"), () => "");
        }
      }
      if (truth(whenTruthy(!truth(reqId), () => field(ad, "extJson")))) {
        try {
          dynamic ext = decodeWireJson(field(ad, "extJson"));
          reqId = whenFalsy(
            field(field(ext, "contextInfo"), "req_id"),
            () => "",
          );
        } catch (_) {}
      }
      if (truth(
        whenTruthy(
          !truth(reqId),
          () => field(field(ad, "adLogId"), "requestId"),
        ),
      )) {
        reqId = field(field(ad, "adLogId"), "requestId");
      }
      if (truth(whenTruthy(!truth(reqId), () => field(ad, "reqId")))) {
        reqId = field(ad, "reqId");
      }
    }
  } catch (_) {}
  return <String, dynamic>{
    "status": 200,
    "body": <String, dynamic>{
      "code": 200,
      "ads": whenFalsy(field(raw, "ads"), () => null),
      "message": whenFalsy(field(raw, "message"), () => null),
      "extra": <String, dynamic>{"reqId": reqId},
    },
  };
}

Future<Json> _adListeningRights(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"entrance": "FREE_LISTEN_RN"};
  return context.request(
    "/api/ad/homepage/free/tab/extend/v2",
    data,
    requestOptions(query, "xeapi"),
  );
}

Future<Json> _aidjContentRcmd(ModuleContext context, Json query) async {
  dynamic extInfo = <String, dynamic>{};
  if (truth(!wireEqual(field(query, "latitude"), missing))) {
    extInfo["lbsInfoList"] = <dynamic>[
      <String, dynamic>{
        "lat": field(query, "latitude"),
        "lon": field(query, "longitude"),
        "time": (wireNumber(dateMillis(context.now())) / wireNumber(1000)),
      },
    ];
  }
  extInfo["noAidjToAidj"] = false;
  extInfo["lastRequestTimestamp"] = dateMillis(context.now());
  extInfo["listenedTs"] = false;
  dynamic data = <String, dynamic>{"extInfo": wireJson(extInfo)};
  return context.request(
    "/api/aidj/content/rcmd/info",
    data,
    requestOptions(query),
  );
}

Future<Json> _album(ModuleContext context, Json query) async {
  return context.request(
    ["/api/v1/album/", wireString(field(query, "id"))].join(),
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _albumDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    "/api/vipmall/albumproduct/detail",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _albumDetailDynamic(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    "/api/album/detail/dynamic",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _albumList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "total": true,
    "area": whenFalsy(field(query, "area"), () => "ALL"),
    "type": field(query, "type"),
  };
  return context.request(
    "/api/vipmall/albumproduct/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _albumListStyle(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 10),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "total": true,
    "area": whenFalsy(field(query, "area"), () => "Z_H"),
  };
  return context.request(
    "/api/vipmall/appalbum/album/style",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _albumNew(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "total": true,
    "area": whenFalsy(field(query, "area"), () => "ALL"),
  };
  return context.request(
    "/api/album/new",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _albumNewest(ModuleContext context, Json query) async {
  return context.request(
    "/api/discovery/newAlbum",
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _albumPrivilege(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request("/api/album/privilege", data, requestOptions(query));
}

Future<Json> _albumSongsaleboard(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "albumType": whenFalsy(field(query, "albumType"), () => 0),
  };
  dynamic type = whenFalsy(field(query, "type"), () => "daily");
  if (truth((type == "year"))) {
    data = <String, dynamic>{...asFields(data), "year": field(query, "year")};
  }
  return context.request(
    ["/api/feealbum/songsaleboard/", wireString(type), "/type"].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _albumSub(ModuleContext context, Json query) async {
  query["t"] = (truth(wireEqual(field(query, "t"), 1)) ? "sub" : "unsub");
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    ["/api/album/", wireString(field(query, "t"))].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _albumSublist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 25),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "total": true,
  };
  return context.request(
    "/api/album/sublist",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _artistAlbum(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "total": true,
  };
  return context.request(
    ["/api/artist/albums/", wireString(field(query, "id"))].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _artistDesc(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    "/api/artist/introduction",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _artistDetail(ModuleContext context, Json query) async {
  return context.request("/api/artist/head/info/get", <String, dynamic>{
    "id": field(query, "id"),
  }, requestOptions(query));
}

Future<Json> _artistDetailDynamic(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    "/api/artist/detail/dynamic",
    data,
    requestOptions(query),
  );
}

Future<Json> _artistFans(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "limit": whenFalsy(field(query, "limit"), () => 20),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request(
    "/api/artist/fans/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _artistFollowCount(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    "/api/artist/follow/count/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _artistList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "initial": (truth(wireIsNan(field(query, "initial")))
        ? whenFalsy(
            wireCharCode(
              wireUpper(whenFalsy(field(query, "initial"), () => "")),
            ),
            () => missing,
          )
        : field(query, "initial")),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "total": true,
    "type": whenFalsy(field(query, "type"), () => "1"),
    "area": field(query, "area"),
  };
  return context.request(
    "/api/v1/artist/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _artistMv(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "artistId": field(query, "id"),
    "limit": field(query, "limit"),
    "offset": field(query, "offset"),
    "total": true,
  };
  return context.request(
    "/api/artist/mvs",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _artistNewMv(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 20),
    "startTimestamp": whenFalsy(field(query, "before"), () => context.millis()),
  };
  return context.request(
    "/api/sub/artist/new/works/mv/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _artistNewSong(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 20),
    "startTimestamp": whenFalsy(field(query, "before"), () => context.millis()),
  };
  return context.request(
    "/api/sub/artist/new/works/song/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _artistNewSongMvListV2(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "startTimestamp": whenFalsy(
      whenFalsy(field(query, "startTimestamp"), () => field(query, "before")),
      () => context.millis(),
    ),
    "sourceType": whenFalsy(field(query, "sourceType"), () => 1),
    "limit": whenFalsy(field(query, "limit"), () => 10),
    "firstRequest": whenAbsent(field(query, "firstRequest"), () => true),
  };
  return context.request(
    "/api/sub/artist/new/works/song-mv/list/v2",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _artistNewSongPlayall(ModuleContext context, Json query) async {
  return context.request(
    "/api/sub/artist/new/works/song/playall",
    <String, dynamic>{},
    requestOptions(query, "eapi"),
  );
}

Future<Json> _artistSongs(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "private_cloud": "true",
    "work_type": 1,
    "order": whenFalsy(field(query, "order"), () => "hot"),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "limit": whenFalsy(field(query, "limit"), () => 100),
  };
  return context.request("/api/v1/artist/songs", data, requestOptions(query));
}

Future<Json> _artistSub(ModuleContext context, Json query) async {
  query["t"] = (truth(wireEqual(field(query, "t"), 1)) ? "sub" : "unsub");
  dynamic data = <String, dynamic>{
    "artistId": field(query, "id"),
    "artistIds": wireAdd(wireAdd("[", field(query, "id")), "]"),
  };
  return context.request(
    ["/api/artist/", wireString(field(query, "t"))].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _artistSublist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 25),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "total": true,
  };
  return context.request(
    "/api/artist/sublist",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _artistTopSong(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    "/api/artist/top/song",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _artistVideo(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "artistId": field(query, "id"),
    "page": wireJson(<String, dynamic>{
      "size": whenFalsy(field(query, "size"), () => 10),
      "cursor": whenFalsy(field(query, "cursor"), () => 0),
    }),
    "tab": 0,
    "order": whenFalsy(field(query, "order"), () => 0),
  };
  return context.request(
    "/api/mlog/artist/video",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _artists(ModuleContext context, Json query) async {
  return context.request(
    ["/api/v1/artist/", wireString(field(query, "id"))].join(),
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _banner(ModuleContext context, Json query) async {
  dynamic type = whenFalsy(
    field(<String, dynamic>{
      "0": "pc",
      "1": "android",
      "2": "iphone",
      "3": "ipad",
    }, whenFalsy(field(query, "type"), () => 0)),
    () => "pc",
  );
  return context.request("/api/v2/banner/get", <String, dynamic>{
    "clientType": type,
  }, requestOptions(query));
}

Future<Json> _bannerV3(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "clientType": whenFalsy(field(query, "clientType"), () => "android"),
  };
  return context.request(
    "/api/banner/get/v3",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _broadcastCategoryRegionGet(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/voice/broadcast/category/region/get",
    data,
    requestOptions(query),
  );
}

Future<Json> _broadcastChannelCollectList(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{
    "contentType": "BROADCAST",
    "limit": whenFalsy(field(query, "limit"), () => "99999"),
    "timeReverseOrder": "true",
    "startDate": "4762584922000",
  };
  return context.request(
    "/api/content/channel/collect/list",
    data,
    requestOptions(query),
  );
}

Future<Json> _broadcastChannelCurrentinfo(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{"channelId": field(query, "id")};
  return context.request(
    "/api/voice/broadcast/channel/currentinfo",
    data,
    requestOptions(query),
  );
}

Future<Json> _broadcastChannelList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "categoryId": whenFalsy(field(query, "categoryId"), () => "0"),
    "regionId": whenFalsy(field(query, "regionId"), () => "0"),
    "limit": whenFalsy(field(query, "limit"), () => "20"),
    "lastId": whenFalsy(field(query, "lastId"), () => "0"),
    "score": whenFalsy(field(query, "score"), () => "-1"),
  };
  return context.request(
    "/api/voice/broadcast/channel/list",
    data,
    requestOptions(query),
  );
}

Future<Json> _broadcastSub(ModuleContext context, Json query) async {
  query["t"] = (truth(wireEqual(field(query, "t"), 1)) ? "false" : "true");
  dynamic data = <String, dynamic>{
    "contentType": "BROADCAST",
    "contentId": field(query, "id"),
    "cancelCollect": field(query, "t"),
  };
  return context.request(
    "/api/content/interact/collect",
    data,
    requestOptions(query),
  );
}

Future<Json> _calendar(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "startTime": whenFalsy(field(query, "startTime"), () => context.millis()),
    "endTime": whenFalsy(field(query, "endTime"), () => context.millis()),
  };
  return context.request(
    "/api/mcalendar/detail",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _captchaSafeSent(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "ctcode": whenFalsy(field(query, "ctcode"), () => "86"),
  };
  return context.request(
    "/api/sms/captcha/safe/sent",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _captchaSent(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "ctcode": whenFalsy(field(query, "ctcode"), () => "86"),
    "secrete": "music_middleuser_pclogin",
    "cellphone": field(query, "phone"),
  };
  return context.request(
    "/api/sms/captcha/sent",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _captchaSentV1(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "ctcode": whenFalsy(field(query, "ctcode"), () => "86"),
    "secrete": "music_middleuser_pclogin",
    "cellphone": field(query, "phone"),
    "scene": "0",
  };
  return context.request(
    "/api/middle/captcha/sent/v1",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _captchaVerify(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "ctcode": whenFalsy(field(query, "ctcode"), () => "86"),
    "cellphone": field(query, "phone"),
    "captcha": field(query, "captcha"),
  };
  return context.request(
    "/api/sms/captcha/verify",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _cellphoneExistenceCheck(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "cellphone": field(query, "phone"),
    "countrycode": field(query, "countrycode"),
  };
  return context.request(
    "/api/cellphone/existence/check",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _chartDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "chartCode": field(query, "chartCode"),
    "targetId": field(query, "targetId"),
    "targetType": field(query, "targetType"),
  };
  return context.request("/api/chart/detail", data, requestOptions(query));
}

Future<Json> _chartSongDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "chartCode": field(query, "chartCode"),
    "targetId": field(query, "targetId"),
    "targetType": field(query, "targetType"),
  };
  return context.request("/api/chart/song/detail", data, requestOptions(query));
}

Future<Json> _cloudImport(ModuleContext context, Json query) async {
  query["id"] = whenFalsy(field(query, "id"), () => (-wireNumber(2)));
  query["artist"] = whenFalsy(field(query, "artist"), () => "未知");
  query["album"] = whenFalsy(field(query, "album"), () => "未知");
  dynamic checkData = <String, dynamic>{
    "uploadType": 0,
    "songs": wireJson(<dynamic>[
      <String, dynamic>{
        "md5": field(query, "md5"),
        "songId": field(query, "id"),
        "bitrate": field(query, "bitrate"),
        "fileSize": field(query, "fileSize"),
      },
    ]),
  };
  dynamic res = (await context.request(
    "/api/cloud/upload/check/v2",
    checkData,
    requestOptions(query),
  ));
  dynamic importData = <String, dynamic>{
    "uploadType": 0,
    "songs": wireJson(<dynamic>[
      <String, dynamic>{
        "songId": field(field(field(field(res, "body"), "data"), 0), "songId"),
        "bitrate": field(query, "bitrate"),
        "song": field(query, "song"),
        "artist": field(query, "artist"),
        "album": field(query, "album"),
        "fileName": wireAdd(
          wireAdd(field(query, "song"), "."),
          field(query, "fileType"),
        ),
      },
    ]),
  };
  return context.request(
    "/api/cloud/user/song/import",
    importData,
    requestOptions(query),
  );
}

Future<Json> _cloudLyricGet(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "userId": field(query, "uid"),
    "songId": field(query, "sid"),
    "lv": (-wireNumber(1)),
    "kv": (-wireNumber(1)),
  };
  return context.request(
    "/api/cloud/lyric/get",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _cloudMatch(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "userId": field(query, "uid"),
    "songId": field(query, "sid"),
    "adjustSongId": field(query, "asid"),
  };
  return context.request(
    "/api/cloud/user/song/match",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _cloudUploadComplete(ModuleContext context, Json query) async {
  dynamic songId = field(query, "songId");
  dynamic resourceId = field(query, "resourceId");
  dynamic md5 = field(query, "md5");
  dynamic filename = field(query, "filename");
  dynamic song = field(query, "song");
  dynamic artist = field(query, "artist");
  dynamic album = field(query, "album");
  dynamic bitrate = (field(query, "bitrate") == missing
      ? 999000
      : field(query, "bitrate"));
  if (truth(
    whenFalsy(
      whenFalsy(
        whenFalsy(!truth(songId), () => !truth(resourceId)),
        () => !truth(md5),
      ),
      () => !truth(filename),
    ),
  )) {
    return <String, dynamic>{
      "status": 400,
      "body": <String, dynamic>{
        "code": 400,
        "msg": "缺少必要参数: songId, resourceId, md5, filename",
      },
    };
  }
  dynamic songName = whenFalsy(
    song,
    () => wireReplace(filename, RegExp("\\.[^.]+\$"), ""),
  );
  dynamic res2 = (await context.request(
    "/api/upload/cloud/info/v2",
    <String, dynamic>{
      "md5": md5,
      "songid": songId,
      "filename": filename,
      "song": songName,
      "album": whenFalsy(album, () => "未知专辑"),
      "artist": whenFalsy(artist, () => "未知艺术家"),
      "bitrate": wireString(bitrate),
      "resourceId": resourceId,
    },
    requestOptions(query),
  ));
  if (truth((field(field(res2, "body"), "code") != 200))) {
    return <String, dynamic>{
      "status": whenFalsy(field(res2, "status"), () => 500),
      "body": <String, dynamic>{
        "code": whenFalsy(field(field(res2, "body"), "code"), () => 500),
        "msg": whenFalsy(field(field(res2, "body"), "msg"), () => "上传云盘信息失败"),
        "detail": field(res2, "body"),
      },
    };
  }
  dynamic res3 = (await context.request("/api/cloud/pub/v2", <String, dynamic>{
    "songid": field(field(res2, "body"), "songId"),
  }, requestOptions(query)));
  return <String, dynamic>{
    "status": 200,
    "body": <String, dynamic>{
      "code": 200,
      "data": <String, dynamic>{
        "songId": field(field(res2, "body"), "songId"),
        ...asFields(field(res3, "body")),
      },
    },
    "cookie": field(res2, "cookie"),
  };
}

Future<Json> _cloudsearch(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "s": field(query, "keywords"),
    "type": whenFalsy(field(query, "type"), () => 1),
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "total": true,
  };
  return context.request("/api/cloudsearch/pc", data, requestOptions(query));
}

Future<Json> _comment(ModuleContext context, Json query) async {
  query["t"] = field(<String, dynamic>{
    "1": "add",
    "0": "delete",
    "2": "reply",
  }, field(query, "t"));
  query["type"] = field(resourcePrefixes, field(query, "type"));
  dynamic data = <String, dynamic>{
    "threadId": wireAdd(field(query, "type"), field(query, "id")),
  };
  if (truth(wireEqual(field(query, "type"), "A_EV_2_"))) {
    data["threadId"] = field(query, "threadId");
  }
  if (truth(wireEqual(field(query, "t"), "add"))) {
    data["content"] = field(query, "content");
  } else {
    if (truth(wireEqual(field(query, "t"), "delete"))) {
      data["commentId"] = field(query, "commentId");
    } else {
      if (truth(wireEqual(field(query, "t"), "reply"))) {
        data["commentId"] = field(query, "commentId");
        data["content"] = field(query, "content");
      }
    }
  }
  return context.request(
    ["/api/resource/comments/", wireString(field(query, "t"))].join(),
    data,
    requestOptions(query, "eapi", "v2"),
  );
}

Future<Json> _commentAdd(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "threadId": wireAdd(
      field(resourcePrefixes, field(query, "type")),
      field(query, "id"),
    ),
    "content": field(query, "content"),
    "resourceType": "0",
    "expressionPicId": "-1",
    "bubbleId": "-1",
  };
  return context.request(
    "/api/resource/comments/add",
    data,
    requestOptions(query, "xeapi", "v3"),
  );
}

Future<Json> _commentAlbum(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "rid": field(query, "id"),
    "limit": whenFalsy(field(query, "limit"), () => 20),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "beforeTime": whenFalsy(field(query, "before"), () => 0),
  };
  return context.request(
    [
      "/api/v1/resource/comments/R_AL_3_",
      wireString(field(query, "id")),
    ].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _commentDefaultText(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"threadId": field(query, "threadId")};
  return context.request(
    "/api/comment/default/text",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _commentDelete(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "commentId": field(query, "cid"),
    "threadId": wireAdd(
      field(resourcePrefixes, field(query, "type")),
      field(query, "id"),
    ),
  };
  return context.request(
    "/api/resource/comments/delete",
    data,
    requestOptions(query, "xeapi"),
  );
}

Future<Json> _commentDj(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "rid": field(query, "id"),
    "limit": whenFalsy(field(query, "limit"), () => 20),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "beforeTime": whenFalsy(field(query, "before"), () => 0),
  };
  return context.request(
    [
      "/api/v1/resource/comments/A_DJ_1_",
      wireString(field(query, "id")),
    ].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _commentEvent(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 20),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "beforeTime": whenFalsy(field(query, "before"), () => 0),
  };
  return context.request(
    ["/api/v1/resource/comments/", wireString(field(query, "threadId"))].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _commentFloor(ModuleContext context, Json query) async {
  query["type"] = field(resourcePrefixes, field(query, "type"));
  dynamic data = <String, dynamic>{
    "parentCommentId": field(query, "parentCommentId"),
    "threadId": wireAdd(field(query, "type"), field(query, "id")),
    "time": whenFalsy(field(query, "time"), () => (-wireNumber(1))),
    "limit": whenFalsy(field(query, "limit"), () => 20),
  };
  return context.request(
    "/api/resource/comment/floor/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _commentHot(ModuleContext context, Json query) async {
  query["type"] = field(resourcePrefixes, field(query, "type"));
  dynamic data = <String, dynamic>{
    "rid": field(query, "id"),
    "limit": whenFalsy(field(query, "limit"), () => 20),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "beforeTime": whenFalsy(field(query, "before"), () => 0),
  };
  return context.request(
    [
      "/api/v1/resource/hotcomments/",
      wireString(field(query, "type")),
      wireString(field(query, "id")),
    ].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _commentHotwallSquareInfo(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/comment/hotwall/today/squareinfo/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _commentHugList(ModuleContext context, Json query) async {
  query["type"] = field(
    resourcePrefixes,
    whenFalsy(field(query, "type"), () => 0),
  );
  dynamic threadId = wireAdd(field(query, "type"), field(query, "sid"));
  dynamic data = <String, dynamic>{
    "targetUserId": field(query, "uid"),
    "commentId": field(query, "cid"),
    "cursor": whenFalsy(field(query, "cursor"), () => "-1"),
    "threadId": threadId,
    "pageNo": whenFalsy(field(query, "page"), () => 1),
    "idCursor": whenFalsy(field(query, "idCursor"), () => (-wireNumber(1))),
    "pageSize": whenFalsy(field(query, "pageSize"), () => 100),
  };
  return context.request(
    "/api/v2/resource/comments/hug/list",
    data,
    requestOptions(query),
  );
}

Future<Json> _commentInfoList(ModuleContext context, Json query) async {
  dynamic ids = wireWhere(
    wireMap(
      wireSplit(
        wireString(
          whenFalsy(
            whenFalsy(field(query, "ids"), () => field(query, "id")),
            () => "",
          ),
        ),
        ",",
      ),
      (dynamic id) => wireTrim(id),
    ),
    truth,
  );
  return context.request("/api/resource/commentInfo/list", <String, dynamic>{
    "resourceType": field(
      resourceNumbers,
      wireString(whenFalsy(field(query, "type"), () => 0)),
    ),
    "resourceIds": wireJson(ids),
  }, requestOptions(query, "weapi"));
}

Future<Json> _commentLike(ModuleContext context, Json query) async {
  query["t"] = (truth(wireEqual(field(query, "t"), 1)) ? "like" : "unlike");
  query["type"] = field(resourcePrefixes, field(query, "type"));
  dynamic data = <String, dynamic>{
    "threadId": wireAdd(field(query, "type"), field(query, "id")),
    "commentId": field(query, "cid"),
  };
  if (truth(wireEqual(field(query, "type"), "A_EV_2_"))) {
    data["threadId"] = field(query, "threadId");
  }
  return context.request(
    ["/api/v1/comment/", wireString(field(query, "t"))].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _commentMusic(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "rid": field(query, "id"),
    "limit": whenFalsy(field(query, "limit"), () => 20),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "beforeTime": whenFalsy(field(query, "before"), () => 0),
  };
  return context.request(
    [
      "/api/v1/resource/comments/R_SO_4_",
      wireString(field(query, "id")),
    ].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _commentMv(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "rid": field(query, "id"),
    "limit": whenFalsy(field(query, "limit"), () => 20),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "beforeTime": whenFalsy(field(query, "before"), () => 0),
  };
  return context.request(
    [
      "/api/v1/resource/comments/R_MV_5_",
      wireString(field(query, "id")),
    ].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _commentNew(ModuleContext context, Json query) async {
  query["type"] = field(resourcePrefixes, field(query, "type"));
  dynamic threadId = wireAdd(field(query, "type"), field(query, "id"));
  dynamic pageSize = whenFalsy(field(query, "pageSize"), () => 20);
  dynamic pageNo = whenFalsy(field(query, "pageNo"), () => 1);
  dynamic sortType = whenFalsy(wireNumber(field(query, "sortType")), () => 99);
  if (truth((sortType == 1))) {
    sortType = 99;
  }
  dynamic cursor = "";
  switch (sortType) {
    case 99:
      cursor =
          (wireNumber((wireNumber(pageNo) - wireNumber(1))) *
          wireNumber(pageSize));
      break;
    case 2:
      cursor = wireAdd(
        "normalHot#",
        (wireNumber((wireNumber(pageNo) - wireNumber(1))) *
            wireNumber(pageSize)),
      );
      break;
    case 3:
      cursor = whenFalsy(field(query, "cursor"), () => "0");
      break;
    default:
      break;
  }
  dynamic data = <String, dynamic>{
    "threadId": threadId,
    "pageNo": pageNo,
    "showInner": whenFalsy(field(query, "showInner"), () => true),
    "pageSize": pageSize,
    "cursor": cursor,
    "sortType": sortType,
  };
  return context.request(
    "/api/v2/resource/comments",
    data,
    requestOptions(query),
  );
}

Future<Json> _commentPlaylist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "rid": field(query, "id"),
    "limit": whenFalsy(field(query, "limit"), () => 20),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "beforeTime": whenFalsy(field(query, "before"), () => 0),
  };
  return context.request(
    [
      "/api/v1/resource/comments/A_PL_0_",
      wireString(field(query, "id")),
    ].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _commentReply(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "threadId": wireAdd(
      field(resourcePrefixes, field(query, "type")),
      field(query, "id"),
    ),
    "commentId": field(query, "cid"),
    "content": field(query, "content"),
    "resourceType": "0",
  };
  return context.request(
    "/api/v1/resource/comments/reply",
    data,
    requestOptions(query, "xeapi", "v3"),
  );
}

Future<Json> _commentReport(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "threadId": wireAdd("R_SO_4_", field(query, "id")),
    "commentId": field(query, "cid"),
    "reason": field(query, "reason"),
  };
  return context.request(
    "/api/report/reportcomment",
    data,
    requestOptions(query),
  );
}

Future<Json> _commentVideo(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "rid": field(query, "id"),
    "limit": whenFalsy(field(query, "limit"), () => 20),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "beforeTime": whenFalsy(field(query, "before"), () => 0),
  };
  return context.request(
    [
      "/api/v1/resource/comments/R_VI_62_",
      wireString(field(query, "id")),
    ].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _countriesCodeList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request("/api/lbs/countries/v1", data, requestOptions(query));
}

Future<Json> _creatorAuthinfoGet(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/user/creator/authinfo/get",
    data,
    requestOptions(query),
  );
}

Future<Json> _dailySignin(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "type": whenFalsy(field(query, "type"), () => 0),
  };
  return context.request("/api/point/dailyTask", data, requestOptions(query));
}

Future<Json> _deviceKickoff(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "key": field(query, "deviceKey"),
    "captcha": whenFalsy(field(query, "captcha"), () => ""),
  };
  return context.request(
    "/api/middle/user/security/device/kickoff",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _deviceList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"excStatus": "9"};
  return context.request(
    "/api/middle/user/device/list",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _deviceinfoCenterUpload(ModuleContext context, Json query) async {
  dynamic deviceName = wireTrim(
    wireString(
      whenFalsy(
        whenFalsy(field(query, "deviceName"), () => field(query, "name")),
        () => "",
      ),
    ),
  );
  if (truth(!truth(deviceName))) {
    return <String, dynamic>{
      "status": 400,
      "body": <String, dynamic>{"code": 400, "msg": "缺少必要参数: deviceName"},
    };
  }
  dynamic data = <String, dynamic>{"deviceName": deviceName};
  return context.request(
    "/api/deviceinfo/center/upload",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _digitalAlbumDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    "/api/vipmall/albumproduct/detail",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _digitalAlbumOrdering(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "business": "Album",
    "paymentMethod": field(query, "payment"),
    "digitalResources": wireJson(<dynamic>[
      <String, dynamic>{
        "business": "Album",
        "resourceID": field(query, "id"),
        "quantity": field(query, "quantity"),
      },
    ]),
    "from": "web",
  };
  return context.request(
    "/api/ordering/web/digital",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _digitalAlbumPurchased(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "total": true,
  };
  return context.request(
    "/api/digitalAlbum/purchased",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _digitalAlbumSales(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"albumIds": field(query, "ids")};
  return context.request(
    "/api/vipmall/albumproduct/album/query/sales",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _dislikeList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/music/dislike/get",
    data,
    requestOptions(query, "xeapi"),
  );
}

Future<Json> _djRadioTop(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "djRadioId": whenFalsy(field(query, "djRadioId"), () => null),
    "sortIndex": whenFalsy(field(query, "sortIndex"), () => 1),
    "dataGapDays": whenFalsy(field(query, "dataGapDays"), () => 7),
    "dataType": whenFalsy(field(query, "dataType"), () => 3),
  };
  return context.request(
    "/api/expert/worksdata/works/top/get",
    data,
    requestOptions(query),
  );
}

Future<Json> _djBanner(ModuleContext context, Json query) async {
  return context.request(
    "/api/djradio/banner/get",
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djCategoryExcludehot(ModuleContext context, Json query) async {
  return context.request(
    "/api/djradio/category/excludehot",
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djCategoryList(ModuleContext context, Json query) async {
  return context.request(
    "/api/dj/radio/category/list",
    <String, dynamic>{},
    requestOptions(query, "xeapi"),
  );
}

Future<Json> _djCategoryRecommend(ModuleContext context, Json query) async {
  return context.request(
    "/api/djradio/home/category/recommend",
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djCatelist(ModuleContext context, Json query) async {
  return context.request(
    "/api/djradio/category/get",
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "rid")};
  return context.request(
    "/api/djradio/v2/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djDifmAllStyleChannel(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "sources": whenFalsy(field(query, "sources"), () => "[0]"),
  };
  return context.request(
    "/api/dj/difm/all/style/channel/v2",
    data,
    requestOptions(query),
  );
}

Future<Json> _djDifmChannelSubscribe(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    "/api/dj/difm/channel/subscribe",
    data,
    requestOptions(query),
  );
}

Future<Json> _djDifmChannelUnsubscribe(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    "/api/dj/difm/channel/unsubscribe",
    data,
    requestOptions(query),
  );
}

Future<Json> _djDifmPlayingTracksList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 5),
    "source": whenFalsy(field(query, "source"), () => 0),
    "channelId": field(query, "channelId"),
  };
  return context.request(
    "/api/dj/difm/playing/tracks/list",
    data,
    requestOptions(query),
  );
}

Future<Json> _djDifmSubscribeChannelsGet(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{
    "sources": whenFalsy(field(query, "sources"), () => "[0]"),
  };
  return context.request(
    "/api/dj/difm/subscribe/channels/get/v2",
    data,
    requestOptions(query),
  );
}

Future<Json> _djHot(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request(
    "/api/djradio/hot/v1",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djPaygift(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "_nmclfl": 1,
  };
  return context.request(
    "/api/djradio/home/paygift/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djPersonalizeRecommend(ModuleContext context, Json query) async {
  return context.request("/api/djradio/personalize/rcmd", <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 6),
  }, requestOptions(query, "weapi"));
}

Future<Json> _djProgram(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "radioId": field(query, "rid"),
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "asc": optionBool(field(query, "asc")),
  };
  return context.request(
    "/api/dj/program/byradio",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djProgramDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    "/api/dj/program/detail",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djProgramToplist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 100),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request(
    "/api/program/toplist/v1",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djProgramToplistHours(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 100),
  };
  return context.request(
    "/api/djprogram/toplist/hours",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djRadioHot(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "cateId": field(query, "cateId"),
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request(
    "/api/djradio/hot",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djRecommend(ModuleContext context, Json query) async {
  return context.request(
    "/api/djradio/recommend/v1",
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djRecommendType(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"cateId": field(query, "type")};
  return context.request(
    "/api/djradio/recommend",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djSub(ModuleContext context, Json query) async {
  query["t"] = (truth(wireEqual(field(query, "t"), 1)) ? "sub" : "unsub");
  dynamic data = <String, dynamic>{"id": field(query, "rid")};
  return context.request(
    ["/api/djradio/", wireString(field(query, "t"))].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djSublist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "total": true,
  };
  return context.request(
    "/api/djradio/get/subed",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djSubscriber(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "time": whenFalsy(field(query, "time"), () => "-1"),
    "id": field(query, "id"),
    "limit": whenFalsy(field(query, "limit"), () => "20"),
    "total": "true",
  };
  return context.request(
    "/api/djradio/subscriber",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djTodayPerfered(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "page": whenFalsy(field(query, "page"), () => 0),
  };
  return context.request(
    "/api/djradio/home/today/perfered",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djToplist(ModuleContext context, Json query) async {
  dynamic typeMap = <String, dynamic>{"new": 0, "hot": 1};
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 100),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "type": whenFalsy(
      field(typeMap, whenFalsy(field(query, "type"), () => "new")),
      () => "0",
    ),
  };
  return context.request(
    "/api/djradio/toplist",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djToplistHours(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 100),
  };
  return context.request(
    "/api/dj/toplist/hours",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djToplistNewcomer(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 100),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request(
    "/api/dj/toplist/newcomer",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djToplistPay(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 100),
  };
  return context.request(
    "/api/djradio/toplist/pay",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _djToplistPopular(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 100),
  };
  return context.request(
    "/api/dj/toplist/popular",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _event(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "pagesize": whenFalsy(field(query, "pagesize"), () => 20),
    "lasttime": whenFalsy(field(query, "lasttime"), () => (-wireNumber(1))),
  };
  return context.request(
    "/api/v1/event/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _eventDel(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "evId")};
  return context.request(
    "/api/event/delete",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _eventForward(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "forwards": field(query, "forwards"),
    "id": field(query, "evId"),
    "eventUserId": field(query, "uid"),
  };
  return context.request("/api/event/forward", data, requestOptions(query));
}

Future<Json> _eventPrivacy(ModuleContext context, Json query) async {
  dynamic eventId = wireTrim(
    wireString(whenAbsent(field(query, "evId"), () => "")),
  );
  dynamic rawPrivacy = wireTrim(
    wireString(whenAbsent(field(query, "privacy"), () => "")),
  );
  dynamic privacy = wireNumber(rawPrivacy);
  if (truth(
    whenFalsy(
      whenFalsy(
        whenFalsy(!truth(eventId), () => !truth(rawPrivacy)),
        () => !truth(isWireInteger(privacy)),
      ),
      () => !truth(wireContains(<int>{0, 1, 2, 6}, privacy)),
    ),
  )) {
    return <String, dynamic>{
      "status": 400,
      "body": <String, dynamic>{
        "code": 400,
        "message": "evId is required and privacy must be one of 0, 1, 2, 6",
      },
      "cookie": <dynamic>[],
    };
  }
  dynamic data = <String, dynamic>{"eventId": eventId, "privacy": privacy};
  return context.request("/api/event/privacy/op", data, requestOptions(query));
}

Future<Json> _eventSearch(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "keyword": whenFalsy(
      whenFalsy(field(query, "keyword"), () => field(query, "keywords")),
      () => "",
    ),
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request(
    "/api/event/search/list/get/v1",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _fansGroupDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "groupId": whenFalsy(
      whenFalsy(field(query, "groupId"), () => field(query, "id")),
      () => "",
    ),
    "scene": whenFalsy(field(query, "scene"), () => ""),
  };
  return context.request(
    "/api/social/fansgroup/bff/detail/get",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _fansGroupFeedRecommend(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "artistSelf": whenFalsy(field(query, "artistSelf"), () => "0"),
    "fansGroupId": whenFalsy(
      whenFalsy(field(query, "fansGroupId"), () => field(query, "groupId")),
      () => "",
    ),
    "cursor": whenFalsy(field(query, "cursor"), () => "0"),
    "size": wireString(whenFalsy(field(query, "size"), () => 10)),
  };
  return context.request(
    "/api/fans/group/feed/recommend/get",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _fansGroupUserGroupDetail(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{
    "groupId": whenFalsy(
      whenFalsy(field(query, "groupId"), () => field(query, "id")),
      () => "",
    ),
  };
  return context.request(
    "/api/social/fansgroup/bff/user/group/detail/get",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _fansGroupUserGroups(ModuleContext context, Json query) async {
  return context.request(
    "/api/social/fansgroup/bff/user/groups/get",
    <String, dynamic>{},
    requestOptions(query, "eapi"),
  );
}

Future<Json> _fanscenterBasicinfoAgeGet(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/fanscenter/basicinfo/age/get",
    data,
    requestOptions(query),
  );
}

Future<Json> _fanscenterBasicinfoGenderGet(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/fanscenter/basicinfo/gender/get",
    data,
    requestOptions(query),
  );
}

Future<Json> _fanscenterBasicinfoProvinceGet(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/fanscenter/basicinfo/province/get",
    data,
    requestOptions(query),
  );
}

Future<Json> _fanscenterOverviewGet(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/fanscenter/overview/get",
    data,
    requestOptions(query),
  );
}

Future<Json> _fanscenterTrendList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "startTime": whenFalsy(
      field(query, "startTime"),
      () =>
          (wireNumber(context.millis()) -
          wireNumber(
            (wireNumber(
                  (wireNumber((wireNumber(7) * wireNumber(24))) *
                      wireNumber(3600)),
                ) *
                wireNumber(1000)),
          )),
    ),
    "endTime": whenFalsy(field(query, "endTime"), () => context.millis()),
    "type": whenFalsy(field(query, "type"), () => 0),
  };
  return context.request(
    "/api/fanscenter/trend/list",
    data,
    requestOptions(query),
  );
}

Future<Json> _fmTrash(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "songId": field(query, "id"),
    "alg": "RT",
    "time": whenFalsy(field(query, "time"), () => 25),
  };
  return context.request(
    "/api/radio/trash/add",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _follow(ModuleContext context, Json query) async {
  query["t"] = (truth(wireEqual(field(query, "t"), 1))
      ? "follow"
      : "delfollow");
  return context.request(
    [
      "/api/user/",
      wireString(field(query, "t")),
      "/",
      wireString(field(query, "id")),
    ].join(),
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _getUserids(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"nicknames": field(query, "nicknames")};
  return context.request(
    "/api/user/getUserIds",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _historyRecommendSongs(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/discovery/recommend/songs/history/recent",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _historyRecommendSongsDetail(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{
    "date": whenFalsy(field(query, "date"), () => ""),
  };
  return context.request(
    "/api/discovery/recommend/songs/history/detail",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _homepageBlockPage(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "refresh": whenFalsy(field(query, "refresh"), () => false),
    "cursor": field(query, "cursor"),
  };
  return context.request(
    "/api/homepage/block/page",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _homepageDragonBall(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/homepage/dragon/ball/static",
    data,
    requestOptions(query),
  );
}

Future<Json> _hotTopic(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 20),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request("/api/act/hot", data, requestOptions(query, "weapi"));
}

Future<Json> _hugComment(ModuleContext context, Json query) async {
  query["type"] = field(
    resourcePrefixes,
    whenFalsy(field(query, "type"), () => 0),
  );
  dynamic threadId = wireAdd(field(query, "type"), field(query, "sid"));
  dynamic data = <String, dynamic>{
    "targetUserId": field(query, "uid"),
    "commentId": field(query, "cid"),
    "threadId": threadId,
  };
  return context.request(
    "/api/v2/resource/comments/hug/listener",
    data,
    requestOptions(query),
  );
}

Future<Json> _lbsCityCode(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "bizCode": whenFalsy(field(query, "bizCode"), () => ""),
  };
  return context.request("/api/lbs/city/code", data, requestOptions(query));
}

Future<Json> _like(ModuleContext context, Json query) async {
  query["like"] = (truth(wireEqual(field(query, "like"), "false"))
      ? false
      : true);
  dynamic data = <String, dynamic>{
    "alg": "itembased",
    "trackId": field(query, "id"),
    "like": field(query, "like"),
    "time": "3",
  };
  return context.request(
    "/api/radio/like",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _likeV1(ModuleContext context, Json query) async {
  query["like"] = (truth(wireEqual(field(query, "like"), "false"))
      ? false
      : true);
  dynamic data = <String, dynamic>{
    "alg": "itembased",
    "trackId": field(query, "id"),
    "like": field(query, "like"),
    "time": "3",
  };
  return context.request(
    "/api/v1/radio/like",
    data,
    requestOptions(query, "xeapi", "v3"),
  );
}

Future<Json> _likelist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"uid": field(query, "uid")};
  return context.request("/api/song/like/get", data, requestOptions(query));
}

Future<Json> _listenDataRealtimeReport(
  ModuleContext context,
  Json query,
) async {
  return context.request(
    "/api/content/activity/listen/data/realtime/report",
    <String, dynamic>{"type": whenFalsy(field(query, "type"), () => "week")},
    requestOptions(query),
  );
}

Future<Json> _listenDataReport(ModuleContext context, Json query) async {
  return context.request(
    "/api/content/activity/listen/data/report",
    <String, dynamic>{
      "type": whenFalsy(field(query, "type"), () => "week"),
      "endTime": field(query, "endTime"),
    },
    requestOptions(query),
  );
}

Future<Json> _listenDataSongPlayRank(ModuleContext context, Json query) async {
  return context.request(
    "/api/content/activity/listen/data/song/play/rank",
    <String, dynamic>{
      "type": whenFalsy(field(query, "type"), () => "month"),
      "endTime": field(query, "endTime"),
    },
    requestOptions(query),
  );
}

Future<Json> _listenDataTodaySong(ModuleContext context, Json query) async {
  return context.request(
    "/api/content/activity/listen/data/today/song/play/rank",
    <String, dynamic>{},
    requestOptions(query),
  );
}

Future<Json> _listenDataTotal(ModuleContext context, Json query) async {
  return context.request(
    "/api/content/activity/listen/data/total",
    <String, dynamic>{},
    requestOptions(query),
  );
}

Future<Json> _listenDataYearReport(ModuleContext context, Json query) async {
  return context.request(
    "/api/content/activity/listen/data/year/report",
    <String, dynamic>{},
    requestOptions(query),
  );
}

Future<Json> _listentogetherAccept(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "refer": "inbox_invite",
    "roomId": field(query, "roomId"),
    "inviterId": field(query, "inviterId"),
  };
  return context.request(
    "/api/listen/together/play/invitation/accept",
    data,
    requestOptions(query),
  );
}

Future<Json> _listentogetherEnd(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"roomId": field(query, "roomId")};
  return context.request(
    "/api/listen/together/end/v2",
    data,
    requestOptions(query),
  );
}

Future<Json> _listentogetherHeatbeat(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "roomId": field(query, "roomId"),
    "songId": field(query, "songId"),
    "playStatus": field(query, "playStatus"),
    "progress": field(query, "progress"),
  };
  return context.request(
    "/api/listen/together/heartbeat",
    data,
    requestOptions(query),
  );
}

Future<Json> _listentogetherPlayCommand(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{
    "roomId": field(query, "roomId"),
    "commandInfo": wireJson(<String, dynamic>{
      "commandType": field(query, "commandType"),
      "progress": whenFalsy(field(query, "progress"), () => 0),
      "playStatus": field(query, "playStatus"),
      "formerSongId": field(query, "formerSongId"),
      "targetSongId": field(query, "targetSongId"),
      "clientSeq": field(query, "clientSeq"),
    }),
  };
  return context.request(
    "/api/listen/together/play/command/report",
    data,
    requestOptions(query),
  );
}

Future<Json> _listentogetherRoomCheck(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"roomId": field(query, "roomId")};
  return context.request(
    "/api/listen/together/room/check",
    data,
    requestOptions(query),
  );
}

Future<Json> _listentogetherRoomCreate(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{"refer": "songplay_more"};
  return context.request(
    "/api/listen/together/room/create",
    data,
    requestOptions(query),
  );
}

Future<Json> _listentogetherStatus(ModuleContext context, Json query) async {
  return context.request(
    "/api/listen/together/status/get",
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _listentogetherSyncListCommand(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{
    "roomId": field(query, "roomId"),
    "playlistParam": wireJson(<String, dynamic>{
      "commandType": field(query, "commandType"),
      "version": <dynamic>[
        <String, dynamic>{
          "userId": field(query, "userId"),
          "version": field(query, "version"),
        },
      ],
      "anchorSongId": "",
      "anchorPosition": (-wireNumber(1)),
      "randomList": wireSplit(field(query, "randomList"), ","),
      "displayList": wireSplit(field(query, "displayList"), ","),
    }),
  };
  return context.request(
    "/api/listen/together/sync/list/command/report",
    data,
    requestOptions(query),
  );
}

Future<Json> _listentogetherSyncPlaylistGet(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{"roomId": field(query, "roomId")};
  return context.request(
    "/api/listen/together/sync/playlist/get",
    data,
    requestOptions(query),
  );
}

Future<Json> _login(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "type": "0",
    "https": "true",
    "username": field(query, "email"),
    "password": whenFalsy(
      field(query, "md5_password"),
      () => wireString(wireMd5(field(query, "password"))),
    ),
    "rememberLogin": "true",
  };
  dynamic result = (await context.request(
    "/api/w/login",
    data,
    requestOptions(query),
  ));
  if (truth((field(field(result, "body"), "code") == 502))) {
    return <String, dynamic>{
      "status": 200,
      "body": <String, dynamic>{
        "msg": "账号或密码错误",
        "code": 502,
        "message": "账号或密码错误",
      },
    };
  }
  if (truth((field(field(result, "body"), "code") == 200))) {
    result = <String, dynamic>{
      "status": 200,
      "body": <String, dynamic>{
        ...asFields(
          decodeWireJson(
            wireReplace(
              wireJson(field(result, "body")),
              RegExp("avatarImgId_str"),
              "avatarImgIdStr",
            ),
          ),
        ),
        "cookie": wireJoin(field(result, "cookie"), ";"),
      },
      "cookie": field(result, "cookie"),
    };
  }
  return result;
}

Future<Json> _loginCellphone(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "type": "1",
    "https": "true",
    "phone": field(query, "phone"),
    "countrycode": whenFalsy(field(query, "countrycode"), () => "86"),
    "captcha": field(query, "captcha"),
    wireString(
      (truth(field(query, "captcha")) ? "captcha" : "password"),
    ): (truth(field(query, "captcha"))
        ? field(query, "captcha")
        : whenFalsy(
            field(query, "md5_password"),
            () => wireString(wireMd5(field(query, "password"))),
          )),
    "remember": "true",
    "secureCaptcha": whenFalsy(field(query, "sca"), () => ""),
  };
  dynamic result = (await context.request(
    "/api/w/login/cellphone",
    data,
    requestOptions(query, "weapi"),
  ));
  if (truth((field(field(result, "body"), "code") == 200))) {
    result = <String, dynamic>{
      "status": 200,
      "body": <String, dynamic>{
        ...asFields(
          decodeWireJson(
            wireReplace(
              wireJson(field(result, "body")),
              RegExp("avatarImgId_str"),
              "avatarImgIdStr",
            ),
          ),
        ),
        "cookie": wireJoin(field(result, "cookie"), ";"),
      },
      "cookie": field(result, "cookie"),
    };
  }
  return result;
}

Future<Json> _loginQrKey(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"type": 3};
  dynamic result = (await context.request(
    "/api/login/qrcode/unikey",
    data,
    requestOptions(query),
  ));
  return <String, dynamic>{
    "status": 200,
    "body": <String, dynamic>{"data": field(result, "body"), "code": 200},
    "cookie": field(result, "cookie"),
  };
}

Future<Json> _loginRefresh(ModuleContext context, Json query) async {
  dynamic result = (await context.request(
    "/api/login/token/refresh",
    <String, dynamic>{},
    requestOptions(query),
  ));
  if (truth((field(field(result, "body"), "code") == 200))) {
    result = <String, dynamic>{
      "status": 200,
      "body": <String, dynamic>{
        ...asFields(field(result, "body")),
        "cookie": wireJoin(field(result, "cookie"), ";"),
      },
      "cookie": field(result, "cookie"),
    };
  }
  return result;
}

Future<Json> _loginStatus(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  dynamic result = (await context.request(
    "/api/w/nuser/account/get",
    data,
    requestOptions(query, "weapi"),
  ));
  if (truth((field(field(result, "body"), "code") == 200))) {
    result = <String, dynamic>{
      "status": 200,
      "body": <String, dynamic>{
        "data": <String, dynamic>{...asFields(field(result, "body"))},
      },
      "cookie": field(result, "cookie"),
    };
  }
  return result;
}

Future<Json> _logout(ModuleContext context, Json query) async {
  return context.request(
    "/api/logout",
    <String, dynamic>{},
    requestOptions(query),
  );
}

Future<Json> _lyric(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "tv": (-wireNumber(1)),
    "lv": (-wireNumber(1)),
    "rv": (-wireNumber(1)),
    "kv": (-wireNumber(1)),
    "_nmclfl": 1,
  };
  return context.request("/api/song/lyric", data, requestOptions(query));
}

Future<Json> _lyricNew(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "cp": false,
    "tv": 0,
    "lv": 0,
    "rv": 0,
    "kv": 0,
    "yv": 0,
    "ytv": 0,
    "yrv": 0,
  };
  return context.request("/api/song/lyric/v1", data, requestOptions(query));
}

Future<Json> _middlePlayDoLottery(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "activityId": whenFalsy(field(query, "activityId"), () => "6501202"),
    "drawCount": whenFalsy(field(query, "drawCount"), () => "1"),
  };
  return context.request(
    "/api/middle/play/do/lottery",
    data,
    requestOptions(query, "eapi", "v2"),
  );
}

Future<Json> _middlePlayLotteryRemainChance(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{
    "activityId": whenFalsy(field(query, "activityId"), () => "6501202"),
  };
  return context.request(
    "/api/middle/play/lottery/remain/chance",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _mlogMusicRcmd(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": whenFalsy(field(query, "mvid"), () => 0),
    "type": 2,
    "rcmdType": 20,
    "limit": whenFalsy(field(query, "limit"), () => 10),
    "extInfo": wireJson(<String, dynamic>{"songId": field(query, "songid")}),
  };
  return context.request(
    "/api/mlog/rcmd/feed/list",
    data,
    requestOptions(query),
  );
}

Future<Json> _mlogMycollect(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "time": whenFalsy(field(query, "time"), () => "-1"),
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "mlogType": whenFalsy(field(query, "type"), () => 3),
  };
  return context.request(
    "/api/mlog/mycollect/bytime/get",
    data,
    requestOptions(query, "xeapi"),
  );
}

Future<Json> _mlogToVideo(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"mlogId": field(query, "id")};
  return context.request(
    "/api/mlog/video/convert/id",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _mlogUrl(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "resolution": whenFalsy(field(query, "res"), () => 1080),
    "type": 1,
  };
  return context.request(
    "/api/mlog/detail/v1",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _msgComments(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "beforeTime": whenFalsy(field(query, "before"), () => "-1"),
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "total": "true",
    "uid": field(query, "uid"),
  };
  return context.request(
    ["/api/v1/user/comments/", wireString(field(query, "uid"))].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _msgForwards(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "total": "true",
  };
  return context.request(
    "/api/forwards/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _msgNotices(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "time": whenFalsy(field(query, "lasttime"), () => (-wireNumber(1))),
  };
  return context.request(
    "/api/msg/notices",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _msgPrivate(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "total": "true",
  };
  return context.request(
    "/api/msg/private/users",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _msgPrivateHistory(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "userId": field(query, "uid"),
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "time": whenFalsy(field(query, "before"), () => 0),
    "total": "true",
  };
  return context.request(
    "/api/msg/private/history",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _msgRecentcontact(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/msg/recentcontact/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _musicFirstListenInfo(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"songId": field(query, "id")};
  return context.request(
    "/api/content/activity/music/first/listen/info",
    data,
    requestOptions(query),
  );
}

Future<Json> _musicianCloudbean(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/cloudbean/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _musicianCloudbeanObtain(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "userMissionId": field(query, "id"),
    "period": field(query, "period"),
  };
  return context.request(
    "/api/nmusician/workbench/mission/reward/obtain/new",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _musicianDataOverview(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/creator/musician/statistic/data/overview/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _musicianPlayTrend(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "startTime": field(query, "startTime"),
    "endTime": field(query, "endTime"),
  };
  return context.request(
    "/api/creator/musician/play/count/statistic/data/trend/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _musicianSign(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/creator/user/access",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _musicianTasks(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/nmusician/workbench/mission/cycle/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _musicianTasksNew(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/nmusician/workbench/mission/stage/list ",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _musicianVipTasks(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/nmusician/workbench/special/right/vip/info",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _mvAll(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "tags": wireJson(<String, dynamic>{
      "地区": whenFalsy(field(query, "area"), () => "全部"),
      "类型": whenFalsy(field(query, "type"), () => "全部"),
      "排序": whenFalsy(field(query, "order"), () => "上升最快"),
    }),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "total": "true",
    "limit": whenFalsy(field(query, "limit"), () => 30),
  };
  return context.request("/api/mv/all", data, requestOptions(query));
}

Future<Json> _mvDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "mvid")};
  return context.request(
    "/api/v1/mv/detail",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _mvDetailInfo(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "threadid": ["R_MV_5_", wireString(field(query, "mvid"))].join(),
    "composeliked": true,
  };
  return context.request(
    "/api/comment/commentthread/info",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _mvExclusiveRcmd(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "limit": whenFalsy(field(query, "limit"), () => 30),
  };
  return context.request("/api/mv/exclusive/rcmd", data, requestOptions(query));
}

Future<Json> _mvFirst(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "area": whenFalsy(field(query, "area"), () => ""),
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "total": true,
  };
  return context.request("/api/mv/first", data, requestOptions(query));
}

Future<Json> _mvSub(ModuleContext context, Json query) async {
  query["t"] = (truth(wireEqual(field(query, "t"), 1)) ? "sub" : "unsub");
  dynamic data = <String, dynamic>{
    "mvId": field(query, "mvid"),
    "mvIds": wireAdd(wireAdd("[\"", field(query, "mvid")), "\"]"),
  };
  return context.request(
    ["/api/mv/", wireString(field(query, "t"))].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _mvSublist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 25),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "total": true,
  };
  return context.request(
    "/api/cloudvideo/allvideo/sublist",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _mvUrl(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "r": whenFalsy(field(query, "r"), () => 1080),
  };
  return context.request(
    "/api/song/enhance/play/mv/url",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _nicknameCheck(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"nickname": field(query, "nickname")};
  return context.request(
    "/api/nickname/duplicated",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _personalFm(ModuleContext context, Json query) async {
  return context.request(
    "/api/v1/radio/get",
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _personalFmMode(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "mode": field(query, "mode"),
    "subMode": field(query, "submode"),
    "limit": whenFalsy(field(query, "limit"), () => 3),
  };
  return context.request("/api/v1/radio/get", data, requestOptions(query));
}

Future<Json> _personalized(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "total": true,
    "n": 1000,
  };
  return context.request(
    "/api/personalized/playlist",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _personalizedDjprogram(ModuleContext context, Json query) async {
  return context.request(
    "/api/personalized/djprogram",
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _personalizedMv(ModuleContext context, Json query) async {
  return context.request(
    "/api/personalized/mv",
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _personalizedNewsong(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "type": "recommend",
    "limit": whenFalsy(field(query, "limit"), () => 10),
    "areaId": whenFalsy(field(query, "areaId"), () => 0),
  };
  return context.request(
    "/api/personalized/newsong",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _personalizedPrivatecontent(
  ModuleContext context,
  Json query,
) async {
  return context.request(
    "/api/personalized/privatecontent",
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _personalizedPrivatecontentList(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "total": "true",
    "limit": whenFalsy(field(query, "limit"), () => 60),
  };
  return context.request(
    "/api/v2/privatecontent/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _plCount(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request("/api/pl/count", data, requestOptions(query, "weapi"));
}

Future<Json> _playlistCategoryList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "cat": whenFalsy(field(query, "cat"), () => "全部"),
    "limit": whenFalsy(field(query, "limit"), () => 24),
    "newStyle": true,
  };
  return context.request(
    "/api/playlist/category/list",
    data,
    requestOptions(query),
  );
}

Future<Json> _playlistCatlist(ModuleContext context, Json query) async {
  return context.request(
    "/api/playlist/catalogue",
    <String, dynamic>{},
    requestOptions(query, "eapi"),
  );
}

Future<Json> _playlistCreate(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "name": field(query, "name"),
    "privacy": whenFalsy(field(query, "privacy"), () => "0"),
    "type": whenFalsy(field(query, "type"), () => "NORMAL"),
  };
  return context.request(
    "/api/playlist/create",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _playlistDelete(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "ids": wireAdd(wireAdd("[", field(query, "id")), "]"),
  };
  return context.request(
    "/api/playlist/remove",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _playlistDescUpdate(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "desc": field(query, "desc"),
  };
  return context.request(
    "/api/playlist/desc/update",
    data,
    requestOptions(query),
  );
}

Future<Json> _playlistDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "n": 100000,
    "s": whenFalsy(field(query, "s"), () => 8),
  };
  return context.request(
    "/api/v6/playlist/detail",
    data,
    requestOptions(query),
  );
}

Future<Json> _playlistDetailDynamic(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "n": 100000,
    "s": whenFalsy(field(query, "s"), () => 8),
  };
  return context.request(
    "/api/playlist/detail/dynamic",
    data,
    requestOptions(query),
  );
}

Future<Json> _playlistDetailRcmdGet(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "scene": "playlist_head",
    "playlistId": field(query, "id"),
    "newStyle": "true",
  };
  return context.request(
    "/api/playlist/detail/rcmd/get",
    data,
    requestOptions(query),
  );
}

Future<Json> _playlistHighqualityTags(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/playlist/highquality/tags",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _playlistHot(ModuleContext context, Json query) async {
  return context.request(
    "/api/playlist/hottags",
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _playlistImportNameTaskCreate(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{
    "importStarPlaylist": whenFalsy(
      field(query, "importStarPlaylist"),
      () => false,
    ),
  };
  if (truth(field(query, "local"))) {
    dynamic local = decodeWireJson(field(query, "local"));
    dynamic multiSongs = wireJson(
      wireMap(local, (dynamic e) {
        return <String, dynamic>{
          "songName": field(e, "name"),
          "artistName": field(e, "artist"),
          "albumName": field(e, "album"),
        };
      }),
    );
    data = <String, dynamic>{...asFields(data), "multiSongs": multiSongs};
  } else {
    dynamic playlistName = whenFalsy(
      field(query, "playlistName"),
      () => wireConcat("导入音乐 ", wireLocalDate(context.now())),
    );
    dynamic songs = "";
    if (truth(field(query, "text"))) {
      songs = wireJson(<dynamic>[
        <String, dynamic>{
          "name": playlistName,
          "type": "",
          "url": encodeWholeUri(
            wireConcat("rpc://playlist/import?text=", field(query, "text")),
          ),
        },
      ]);
    }
    if (truth(field(query, "link"))) {
      dynamic link = decodeWireJson(field(query, "link"));
      songs = wireJson(
        wireMap(link, (dynamic e) {
          return <String, dynamic>{
            "name": playlistName,
            "type": "",
            "url": encodeWholeUri(e),
          };
        }),
      );
    }
    data = <String, dynamic>{
      ...asFields(data),
      "playlistName": playlistName,
      "createBusinessCode": missing,
      "extParam": missing,
      "taskIdForLog": "",
      "songs": songs,
    };
  }
  return context.request(
    "/api/playlist/import/name/task/create",
    data,
    requestOptions(query),
  );
}

Future<Json> _playlistImportTaskStatus(
  ModuleContext context,
  Json query,
) async {
  return context.request(
    "/api/playlist/import/task/status/v2",
    <String, dynamic>{
      "taskIds": wireJson(<dynamic>[field(query, "id")]),
    },
    requestOptions(query),
  );
}

Future<Json> _playlistMylike(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "time": whenFalsy(field(query, "time"), () => "-1"),
    "limit": whenFalsy(field(query, "limit"), () => "12"),
  };
  return context.request(
    "/api/mlog/playlist/mylike/bytime/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _playlistNameUpdate(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "name": field(query, "name"),
  };
  return context.request(
    "/api/playlist/update/name",
    data,
    requestOptions(query),
  );
}

Future<Json> _playlistOrderUpdate(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"ids": field(query, "ids")};
  return context.request(
    "/api/playlist/order/update",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _playlistPrivacy(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "id"), "privacy": 0};
  return context.request(
    "/api/playlist/update/privacy",
    data,
    requestOptions(query),
  );
}

Future<Json> _playlistSubscribe(ModuleContext context, Json query) async {
  dynamic path = (truth(wireEqual(field(query, "t"), 1))
      ? "subscribe"
      : "unsubscribe");
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    ...asFields(
      (truth((field(query, "t") == 1))
          ? <String, dynamic>{
              "checkToken": whenFalsy(
                field(query, "checkToken"),
                () => field(clientConfiguration, "checkToken"),
              ),
            }
          : <String, dynamic>{}),
    ),
  };
  query["checkToken"] = "v2";
  return context.request(
    ["/api/playlist/", wireString(path)].join(),
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _playlistSubscribers(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "limit": whenFalsy(field(query, "limit"), () => 20),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request(
    "/api/playlist/subscribers",
    data,
    requestOptions(query),
  );
}

Future<Json> _playlistTagsUpdate(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "tags": field(query, "tags"),
  };
  return context.request(
    "/api/playlist/tags/update",
    data,
    requestOptions(query),
  );
}

Future<Json> _playlistTrackAdd(ModuleContext context, Json query) async {
  query["ids"] = whenFalsy(field(query, "ids"), () => "");
  dynamic data = <String, dynamic>{
    "id": field(query, "pid"),
    "tracks": wireJson(
      wireMap(wireSplit(field(query, "ids"), ","), (dynamic item) {
        return <String, dynamic>{"type": 3, "id": item};
      }),
    ),
  };

  return context.request(
    "/api/playlist/track/add",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _playlistTrackDelete(ModuleContext context, Json query) async {
  query["ids"] = whenFalsy(field(query, "ids"), () => "");
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "tracks": wireJson(
      wireMap(wireSplit(field(query, "ids"), ","), (dynamic item) {
        return <String, dynamic>{"type": 3, "id": item};
      }),
    ),
  };
  return context.request(
    "/api/playlist/track/delete",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _playlistUpdate(ModuleContext context, Json query) async {
  query["desc"] = whenFalsy(field(query, "desc"), () => "");
  query["tags"] = whenFalsy(field(query, "tags"), () => "");
  dynamic data = <String, dynamic>{
    "/api/playlist/desc/update": [
      "{\"id\":",
      wireString(field(query, "id")),
      ",\"desc\":\"",
      wireString(field(query, "desc")),
      "\"}",
    ].join(),
    "/api/playlist/tags/update": [
      "{\"id\":",
      wireString(field(query, "id")),
      ",\"tags\":\"",
      wireString(field(query, "tags")),
      "\"}",
    ].join(),
    "/api/playlist/update/name": [
      "{\"id\":",
      wireString(field(query, "id")),
      ",\"name\":\"",
      wireString(field(query, "name")),
      "\"}",
    ].join(),
  };
  return context.request("/api/batch", data, requestOptions(query));
}

Future<Json> _playlistUpdatePlaycount(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    "/api/playlist/update/playcount",
    data,
    requestOptions(query),
  );
}

Future<Json> _playlistVideoRecent(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/playlist/video/recent",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _playmodeIntelligenceList(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{
    "songId": field(query, "id"),
    "type": "fromPlayOne",
    "playlistId": field(query, "pid"),
    "startMusicId": whenFalsy(field(query, "sid"), () => field(query, "id")),
    "count": whenFalsy(field(query, "count"), () => 1),
  };
  return context.request(
    "/api/playmode/intelligence/list",
    data,
    requestOptions(query),
  );
}

Future<Json> _playmodeSongVector(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"ids": field(query, "ids")};
  return context.request(
    "/api/playmode/song/vector/get",
    data,
    requestOptions(query),
  );
}

Future<Json> _programRecommend(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "cateId": field(query, "type"),
    "limit": whenFalsy(field(query, "limit"), () => 10),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request(
    "/api/program/recommend/v1",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _radioSportGet(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "bpm": whenFalsy(field(query, "bpm"), () => 50),
  };
  return context.request("/api/radio/sport/get", data, requestOptions(query));
}

Future<Json> _rebind(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "captcha": field(query, "captcha"),
    "phone": field(query, "phone"),
    "oldcaptcha": field(query, "oldcaptcha"),
    "ctcode": whenFalsy(field(query, "ctcode"), () => "86"),
  };
  return context.request(
    "/api/user/replaceCellphone",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _recentListenList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/pc/recent/listen/list",
    data,
    requestOptions(query),
  );
}

Future<Json> _recommendCategoryConfigs(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/homepage/daily/song/config/get",
    data,
    requestOptions(query, "xeapi"),
  );
}

Future<Json> _recommendCategorySet(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "tags": wireJson(<String, dynamic>{
      "tagIds": wireMap(
        wireSplit(wireString(field(query, "tags")), ","),
        wireNumber,
      ),
      "categoryId": wireNumber(field(query, "category")),
    }),
  };

  return context.request(
    "/api/homepage/daily/song/tag/save",
    data,
    requestOptions(query, "xeapi"),
  );
}

Future<Json> _recommendCategorySongs(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/homepage/category/daily/song/list",
    data,
    requestOptions(query, "xeapi"),
  );
}

Future<Json> _recommendResource(ModuleContext context, Json query) async {
  return context.request(
    "/api/v1/discovery/recommend/resource",
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _recommendSongs(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"afresh": field(query, "afresh")};
  return context.request(
    "/api/v3/discovery/recommend/songs",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _recommendSongsDislike(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "resId": field(query, "id"),
    "resType": 4,
    "sceneType": 1,
  };
  return context.request(
    "/api/v2/discovery/recommend/dislike",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _recommendSongsV1(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "ispush": whenFalsy(field(query, "ispush"), () => false),
  };
  return context.request(
    "/api/v3/discovery/recommend/songs",
    data,
    requestOptions(query, "xeapi"),
  );
}

Future<Json> _recordRecentAlbum(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 100),
  };
  return context.request(
    "/api/play-record/album/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _recordRecentDj(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 100),
  };
  return context.request(
    "/api/play-record/djradio/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _recordRecentPlaylist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 100),
  };
  return context.request(
    "/api/play-record/playlist/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _recordRecentSong(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 100),
  };
  return context.request(
    "/api/play-record/song/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _recordRecentVideo(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 100),
  };
  return context.request(
    "/api/play-record/newvideo/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _recordRecentVoice(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 100),
  };
  return context.request(
    "/api/play-record/voice/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _registerCellphone(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "captcha": field(query, "captcha"),
    "phone": field(query, "phone"),
    "password": wireString(wireMd5(field(query, "password"))),
    "nickname": field(query, "nickname"),
    "countrycode": whenFalsy(field(query, "countrycode"), () => "86"),
    "force": "false",
  };
  return context.request(
    "/api/w/register/cellphone",
    data,
    requestOptions(query),
  );
}

Future<Json> _relatedAllvideo(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "type": (truth(wireTest(RegExp("^\\d+\$"), field(query, "id"))) ? 0 : 1),
  };
  return context.request(
    "/api/cloudvideo/v1/allvideo/rcmd",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _relayPlayStateSubmit(ModuleContext context, Json query) async {
  dynamic id = field(query, "id");
  dynamic sessionId = field(query, "sessionId");
  dynamic progress = (field(query, "progress") == missing
      ? 0
      : field(query, "progress"));
  dynamic playMode = (field(query, "playMode") == missing
      ? "list_loop"
      : field(query, "playMode"));
  dynamic type = (field(query, "type") == missing
      ? "song"
      : field(query, "type"));
  if (truth(!truth(id))) {
    return <String, dynamic>{
      "status": 400,
      "body": <String, dynamic>{"code": 400, "msg": "缺少必要参数：id"},
    };
  }
  dynamic playStateSubmitReq = wireJson(<String, dynamic>{
    "resource": <String, dynamic>{"id": wireString(id), "type": type},
    "progress": whenFalsy(wireNumber(progress), () => 0),
    "sessionId": whenFalsy(sessionId, () => context.sessionId()),
    "playMode": playMode,
  });
  dynamic data = <String, dynamic>{"playStateSubmitReq": playStateSubmitReq};
  return context.request(
    "/api/relay/play/state/submit",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _repUgcActivityCollect(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "activityId": whenFalsy(field(query, "activityId"), () => "5001"),
  };
  return context.request(
    "/api/rep/ugc/activity/collect",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _repUgcActivityGet(ModuleContext context, Json query) async {
  return context.request(
    "/api/rep/ugc/activity/get",
    <String, dynamic>{},
    requestOptions(query, "eapi"),
  );
}

Future<Json> _repUgcExamInfoGet(ModuleContext context, Json query) async {
  if (truth(!truth(field(query, "examType")))) {
    return <String, dynamic>{
      "status": 400,
      "body": <String, dynamic>{"code": 400, "message": "参数不足"},
    };
  }
  dynamic data = <String, dynamic>{"examType": field(query, "examType")};
  return context.request(
    "/api/rep/ugc/exam/info/get",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _repUgcExamQuestionSingleGet(
  ModuleContext context,
  Json query,
) async {
  if (truth(
    whenFalsy(
      !truth(field(query, "examType")),
      () => !truth(field(query, "taskId")),
    ),
  )) {
    return <String, dynamic>{
      "status": 400,
      "body": <String, dynamic>{"code": 400, "message": "参数不足"},
    };
  }
  dynamic data = <String, dynamic>{
    "examType": field(query, "examType"),
    "taskId": field(query, "taskId"),
  };
  return context.request(
    "/api/rep/ugc/exam/question/single/get",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _repUgcExamResultGet(ModuleContext context, Json query) async {
  if (truth(
    whenFalsy(
      !truth(field(query, "examType")),
      () => !truth(field(query, "taskId")),
    ),
  )) {
    return <String, dynamic>{
      "status": 400,
      "body": <String, dynamic>{"code": 400, "message": "参数不足"},
    };
  }
  dynamic data = <String, dynamic>{
    "examType": field(query, "examType"),
    "taskId": field(query, "taskId"),
  };
  return context.request(
    "/api/rep/ugc/exam/result/get",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _repUgcExamStart(ModuleContext context, Json query) async {
  if (truth(!truth(field(query, "examType")))) {
    return <String, dynamic>{
      "status": 400,
      "body": <String, dynamic>{"code": 400, "message": "参数不足"},
    };
  }
  dynamic data = <String, dynamic>{"examType": field(query, "examType")};
  return context.request(
    "/api/rep/ugc/exam/start",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _repUgcExamSubmit(ModuleContext context, Json query) async {
  if (truth(
    whenFalsy(
      whenFalsy(
        whenFalsy(
          !truth(field(query, "examType")),
          () => !truth(field(query, "taskId")),
        ),
        () => !truth(field(query, "questionId")),
      ),
      () => !truth(field(query, "answer")),
    ),
  )) {
    return <String, dynamic>{
      "status": 400,
      "body": <String, dynamic>{"code": 400, "message": "参数不足"},
    };
  }
  dynamic data = <String, dynamic>{
    "examType": field(query, "examType"),
    "taskId": field(query, "taskId"),
    "questionId": field(query, "questionId"),
    "answer": field(query, "answer"),
  };
  return context.request(
    "/api/rep/ugc/exam/submit",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _repUgcUserCollectVip(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "activityId": whenFalsy(field(query, "activityId"), () => "5001"),
  };
  return context.request(
    "/api/rep/ugc/user/collect-vip",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _repUgcUserGet(ModuleContext context, Json query) async {
  return context.request(
    "/api/rep/ugc/user/get",
    <String, dynamic>{},
    requestOptions(query, "eapi"),
  );
}

Future<Json> _repUgcUserSign(ModuleContext context, Json query) async {
  return context.request(
    "/api/rep/ugc/user/sign",
    <String, dynamic>{},
    requestOptions(query, "eapi"),
  );
}

Future<Json> _repUgcUserVip(ModuleContext context, Json query) async {
  return context.request(
    "/api/rep/ugc/user/vip",
    <String, dynamic>{},
    requestOptions(query, "eapi"),
  );
}

Future<Json> _resourceLike(ModuleContext context, Json query) async {
  query["t"] = (truth(wireEqual(field(query, "t"), 1)) ? "like" : "unlike");
  query["type"] = field(resourcePrefixes, field(query, "type"));
  dynamic data = <String, dynamic>{
    "threadId": wireAdd(field(query, "type"), field(query, "id")),
  };
  if (truth((field(query, "type") == "A_EV_2_"))) {
    data["threadId"] = field(query, "threadId");
  }
  return context.request(
    ["/api/resource/", wireString(field(query, "t"))].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _satiResourceList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "tag": field(query, "tag"),
    "firstQuery": false,
  };
  return context.request(
    "/api/voice/sati/resource/list",
    data,
    requestOptions(query),
  );
}

Future<Json> _satiResourceListMore(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    "/api/voice/sati/resource/list/more/v1",
    data,
    requestOptions(query),
  );
}

Future<Json> _satiResourceSub(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "cancel": whenFalsy(field(query, "cancel"), () => false),
  };
  return context.request(
    "/api/voice/sati/resource/sub",
    data,
    requestOptions(query),
  );
}

Future<Json> _satiResourceSubList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/voice/sati/resource/sub/list",
    data,
    requestOptions(query),
  );
}

Future<Json> _satiTagList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/voice/sati/tag/list",
    data,
    requestOptions(query),
  );
}

Future<Json> _satiTimesceneResourcesGet(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{"firstQuery": false};
  return context.request(
    "/api/voice/sati/timescene/resources/get",
    data,
    requestOptions(query),
  );
}

Future<Json> _search(ModuleContext context, Json query) async {
  if (truth(
    whenTruthy(
      field(query, "type"),
      () => wireEqual(field(query, "type"), "2000"),
    ),
  )) {
    dynamic data = <String, dynamic>{
      "keyword": field(query, "keywords"),
      "scene": "normal",
      "limit": whenFalsy(field(query, "limit"), () => 30),
      "offset": whenFalsy(field(query, "offset"), () => 0),
    };
    return context.request(
      "/api/search/voice/get",
      data,
      requestOptions(query),
    );
  }
  dynamic data = <String, dynamic>{
    "s": field(query, "keywords"),
    "type": whenFalsy(field(query, "type"), () => 1),
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request("/api/search/get", data, requestOptions(query));
}

Future<Json> _searchDefault(ModuleContext context, Json query) async {
  return context.request(
    "/api/search/defaultkeyword/get",
    <String, dynamic>{},
    requestOptions(query),
  );
}

Future<Json> _searchHot(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"type": 1111};
  return context.request("/api/search/hot", data, requestOptions(query));
}

Future<Json> _searchHotDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/hotsearchlist/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _searchLyric(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "keyword": whenFalsy(
      whenFalsy(field(query, "keyword"), () => field(query, "keywords")),
      () => "",
    ),
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request(
    "/api/search/resource/lyric",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _searchMatch(ModuleContext context, Json query) async {
  dynamic songs = <dynamic>[
    <String, dynamic>{
      "title": whenFalsy(field(query, "title"), () => ""),
      "album": whenFalsy(field(query, "album"), () => ""),
      "artist": whenFalsy(field(query, "artist"), () => ""),
      "duration": whenFalsy(field(query, "duration"), () => 0),
      "persistId": field(query, "md5"),
    },
  ];
  dynamic data = <String, dynamic>{"songs": wireJson(songs)};
  return context.request("/api/search/match/new", data, requestOptions(query));
}

Future<Json> _searchMultimatch(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "type": whenFalsy(field(query, "type"), () => 1),
    "s": whenFalsy(field(query, "keywords"), () => ""),
  };
  return context.request(
    "/api/search/suggest/multimatch",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _searchSongListPage(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "keyword": whenFalsy(
      whenFalsy(field(query, "keyword"), () => field(query, "keywords")),
      () => "",
    ),
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "scene": whenFalsy(field(query, "scene"), () => "normal"),
  };
  return context.request(
    "/api/search/song/list/page",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _searchSuggest(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "s": whenFalsy(field(query, "keywords"), () => ""),
  };
  dynamic type = (truth(wireEqual(field(query, "type"), "mobile"))
      ? "keyword"
      : "web");
  return context.request(
    wireAdd("/api/search/suggest/", type),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _searchSuggestMobile(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "keyword": whenFalsy(
      whenFalsy(field(query, "keyword"), () => field(query, "keywords")),
      () => "",
    ),
  };
  return context.request(
    "/api/search/suggest/keyword/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _searchSuggestPc(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "keyword": whenFalsy(field(query, "keyword"), () => ""),
  };
  return context.request(
    "/api/search/pc/suggest/keyword/get",
    data,
    requestOptions(query),
  );
}

Future<Json> _sendAlbum(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "msg": whenFalsy(field(query, "msg"), () => ""),
    "type": "album",
    "userIds": wireAdd(wireAdd("[", field(query, "user_ids")), "]"),
  };
  return context.request("/api/msg/private/send", data, requestOptions(query));
}

Future<Json> _sendPlaylist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "playlist"),
    "type": "playlist",
    "msg": field(query, "msg"),
    "userIds": wireAdd(wireAdd("[", field(query, "user_ids")), "]"),
  };
  return context.request("/api/msg/private/send", data, requestOptions(query));
}

Future<Json> _sendSong(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "msg": whenFalsy(field(query, "msg"), () => ""),
    "type": "song",
    "userIds": wireAdd(wireAdd("[", field(query, "user_ids")), "]"),
  };
  return context.request("/api/msg/private/send", data, requestOptions(query));
}

Future<Json> _sendText(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "type": "text",
    "msg": field(query, "msg"),
    "userIds": wireAdd(wireAdd("[", field(query, "user_ids")), "]"),
  };
  return context.request("/api/msg/private/send", data, requestOptions(query));
}

Future<Json> _setting(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/user/setting",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _shareResource(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "type": whenFalsy(field(query, "type"), () => "song"),
    "msg": whenFalsy(field(query, "msg"), () => ""),
    "id": whenFalsy(field(query, "id"), () => ""),
  };
  return context.request(
    "/api/share/friends/resource",
    data,
    requestOptions(query, "xeapi", "v3"),
  );
}

Future<Json> _sheetList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "abTest": whenFalsy(field(query, "ab"), () => "b"),
  };
  return context.request(
    "/api/music/sheet/list/v1",
    data,
    requestOptions(query),
  );
}

Future<Json> _sheetPreview(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    "/api/music/sheet/preview/info",
    data,
    requestOptions(query),
  );
}

Future<Json> _signHappyInfo(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/sign/happy/info",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _signinProgress(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "moduleId": whenFalsy(
      field(query, "moduleId"),
      () => "1207signin-1207signin",
    ),
  };
  return context.request(
    "/api/act/modules/signin/v2/progress",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _simiArtist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"artistid": field(query, "id")};
  return context.request(
    "/api/discovery/simiArtist",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _simiMv(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"mvid": field(query, "mvid")};
  return context.request(
    "/api/discovery/simiMV",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _simiPlaylist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "songid": field(query, "id"),
    "limit": whenFalsy(field(query, "limit"), () => 50),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request(
    "/api/discovery/simiPlaylist",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _simiSong(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "songid": field(query, "id"),
    "limit": whenFalsy(field(query, "limit"), () => 50),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request(
    "/api/v1/discovery/simiSong",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _simiUser(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "songid": field(query, "id"),
    "limit": whenFalsy(field(query, "limit"), () => 50),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request(
    "/api/discovery/simiUser",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _songChorus(ModuleContext context, Json query) async {
  return context.request("/api/song/chorus", <String, dynamic>{
    "ids": wireJson(<dynamic>[field(query, "id")]),
  }, requestOptions(query));
}

Future<Json> _songCloudDownload(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"songId": field(query, "id")};
  return context.request(
    "/api/cloud/dowonload",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _songCopyrightRcmd(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "songid": whenFalsy(field(query, "songid"), () => field(query, "id")),
  };
  return context.request(
    "/api/song/copyright/rcmd",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _songCreators(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"songId": field(query, "id")};
  return context.request("/api/song/creators", data, requestOptions(query));
}

Future<Json> _songDetail(ModuleContext context, Json query) async {
  query["ids"] = wireSplit(field(query, "ids"), RegExp("\\s*,\\s*"));
  dynamic data = <String, dynamic>{
    "c": wireAdd(
      wireAdd(
        "[",
        wireJoin(
          wireMap(
            field(query, "ids"),
            (dynamic id) => wireAdd(wireAdd("{\"id\":", id), "}"),
          ),
          ",",
        ),
      ),
      "]",
    ),
  };
  return context.request(
    "/api/v3/song/detail",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _songDownlist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => "20"),
    "offset": whenFalsy(field(query, "offset"), () => "0"),
    "total": "true",
  };
  return context.request(
    "/api/member/song/downlist",
    data,
    requestOptions(query),
  );
}

Future<Json> _songDownloadUrl(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "br": wireInteger(whenFalsy(field(query, "br"), () => 999000)),
  };
  return context.request(
    "/api/song/enhance/download/url",
    data,
    requestOptions(query),
  );
}

Future<Json> _songDownloadUrlV1(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "immerseType": "c51",
    "level": field(query, "level"),
  };
  dynamic options = requestOptions(query);
  if (truth((field(query, "level") == "vivid"))) {
    dynamic cookie = field(options, "cookie");
    options["cookie"] = <String, dynamic>{
      ...asFields(
        (truth((wireType(cookie) == "string")) ? parseCookies(cookie) : cookie),
      ),
      "os": "android",
      "appver": "9.5.61",
    };
  }
  return context.request("/api/song/enhance/download/url/v1", data, options);
}

Future<Json> _songDynamicCover(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"songId": field(query, "id")};
  return context.request(
    "/api/songplay/dynamic-cover",
    data,
    requestOptions(query),
  );
}

Future<Json> _songLike(ModuleContext context, Json query) async {
  dynamic like = (field(query, "like") != "false");
  dynamic data = <String, dynamic>{
    "trackId": field(query, "id"),
    "userid": field(query, "uid"),
    "like": like,
  };
  return context.request("/api/song/like", data, requestOptions(query));
}

Future<Json> _songLikeCheck(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"trackIds": field(query, "ids")};
  return context.request("/api/song/like/check", data, requestOptions(query));
}

Future<Json> _songLyricsMark(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"songId": field(query, "id")};
  return context.request(
    "/api/song/play/lyrics/mark/song",
    data,
    requestOptions(query),
  );
}

Future<Json> _songLyricsMarkAdd(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "songId": field(query, "id"),
    "markId": whenFalsy(field(query, "markId"), () => ""),
    "data": whenFalsy(field(query, "data"), () => "[]"),
  };
  return context.request(
    "/api/song/play/lyrics/mark/add",
    data,
    requestOptions(query),
  );
}

Future<Json> _songLyricsMarkDel(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"markIds": field(query, "id")};
  return context.request(
    "/api/song/play/lyrics/mark/del",
    data,
    requestOptions(query),
  );
}

Future<Json> _songLyricsMarkUserPage(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 10),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request(
    "/api/song/play/lyrics/mark/user/page",
    data,
    requestOptions(query),
  );
}

Future<Json> _songMonthdownlist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => "20"),
    "offset": whenFalsy(field(query, "offset"), () => "0"),
    "total": "true",
  };
  return context.request(
    "/api/member/song/monthdownlist",
    data,
    requestOptions(query),
  );
}

Future<Json> _songMusicDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"songId": field(query, "id")};
  return context.request(
    "/api/song/music/detail/get",
    data,
    requestOptions(query),
  );
}

Future<Json> _songOrderUpdate(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "pid": field(query, "pid"),
    "trackIds": field(query, "ids"),
    "op": "update",
  };
  return context.request(
    "/api/playlist/manipulate/tracks",
    data,
    requestOptions(query),
  );
}

Future<Json> _songPurchased(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 20),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request(
    "/api/single/mybought/song/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _songRedCount(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"songId": field(query, "id")};
  return context.request("/api/song/red/count", data, requestOptions(query));
}

Future<Json> _songSimiGet(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "positionCode": "toolBarRcmdSong",
    "resourceId": field(query, "id"),
    "resourceType": "song",
  };
  return context.request(
    "/api/link/position/show/resource",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _songSingledownlist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => "20"),
    "offset": whenFalsy(field(query, "offset"), () => "0"),
    "total": "true",
  };
  return context.request(
    "/api/member/song/singledownlist",
    data,
    requestOptions(query),
  );
}

Future<Json> _songUrlNcmget(ModuleContext context, Json query) async {
  return <String, dynamic>{
    "status": 200,
    "body": <String, dynamic>{"code": 200, "data": <dynamic>[]},
  };
}

Future<Json> _songWikiInfo(ModuleContext context, Json query) async {
  dynamic extJson = <String, dynamic>{
    "states": <String, dynamic>{
      "playingResource": <String, dynamic>{
        "current": field(query, "id"),
        "scene": "songWiki",
      },
    },
  };
  dynamic data = <String, dynamic>{
    "extJson": wireJson(extJson),
    "positionCode": "songWikiMainPosition",
  };
  return context.request(
    "/api/link/page/parent/relation/construct/info",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _songWikiSummary(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"songId": field(query, "id")};
  return context.request(
    "/api/song/play/about/block/page",
    data,
    requestOptions(query),
  );
}

Future<Json> _starpickCommentsSummary(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "cursor": wireJson(<String, dynamic>{
      "offset": 0,
      "blockCodeOrderList": <dynamic>["HOMEPAGE_BLOCK_NEW_HOT_COMMENT"],
      "refresh": true,
    }),
  };
  return context.request(
    "/api/homepage/block/page",
    data,
    requestOptions(query),
  );
}

Future<Json> _styleAlbum(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "cursor": whenFalsy(field(query, "cursor"), () => 0),
    "size": whenFalsy(field(query, "size"), () => 20),
    "tagId": field(query, "tagId"),
    "sort": whenFalsy(field(query, "sort"), () => 0),
  };
  return context.request(
    "/api/style-tag/home/album",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _styleArtist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "cursor": whenFalsy(field(query, "cursor"), () => 0),
    "size": whenFalsy(field(query, "size"), () => 20),
    "tagId": field(query, "tagId"),
    "sort": 0,
  };
  return context.request(
    "/api/style-tag/home/artist",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _styleDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"tagId": field(query, "tagId")};
  return context.request(
    "/api/style-tag/home/head",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _styleList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/tag/list/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _stylePlaylist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "cursor": whenFalsy(field(query, "cursor"), () => 0),
    "size": whenFalsy(field(query, "size"), () => 20),
    "tagId": field(query, "tagId"),
    "sort": 0,
  };
  return context.request(
    "/api/style-tag/home/playlist",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _stylePreference(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/tag/my/preference/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _styleSong(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "cursor": whenFalsy(field(query, "cursor"), () => 0),
    "size": whenFalsy(field(query, "size"), () => 20),
    "tagId": field(query, "tagId"),
    "sort": whenFalsy(field(query, "sort"), () => 0),
  };
  return context.request(
    "/api/style-tag/home/song",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _summaryAnnual(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  dynamic key =
      (truth(
        (wireNumber(
              wireIndex(<dynamic>[
                "2017",
                "2018",
                "2019",
              ], field(query, "year")),
            ) >
            wireNumber((-wireNumber(1)))),
      )
      ? "userdata"
      : "data");
  return context.request(
    [
      "/api/activity/summary/annual/",
      wireString(field(query, "year")),
      "/",
      wireString(key),
    ].join(),
    data,
    requestOptions(query),
  );
}

Future<Json> _thinktankAuditResourceDetail(
  ModuleContext context,
  Json query,
) async {
  dynamic data = <String, dynamic>{
    "type": whenFalsy(field(query, "type"), () => "4"),
  };
  return context.request(
    "/api/thinktank/audit/resource/detail",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _thinktankAuditResourceUpdate(
  ModuleContext context,
  Json query,
) async {
  if (truth(
    whenFalsy(
      !truth(field(query, "taskId")),
      () => !truth(field(query, "judgement")),
    ),
  )) {
    return <String, dynamic>{
      "status": 400,
      "body": <String, dynamic>{"code": 400, "message": "参数不足"},
    };
  }
  dynamic data = <String, dynamic>{
    "type": whenFalsy(field(query, "type"), () => "4"),
    "taskId": field(query, "taskId"),
    "judgement": field(query, "judgement"),
  };
  return context.request(
    "/api/thinktank/audit/resource/update",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _thresholdDetailGet(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/influencer/web/apply/threshold/detail/get",
    data,
    requestOptions(query),
  );
}

Future<Json> _topAlbum(ModuleContext context, Json query) async {
  dynamic date = context.now();
  dynamic data = <String, dynamic>{
    "area": whenFalsy(field(query, "area"), () => "ALL"),
    "limit": whenFalsy(field(query, "limit"), () => 50),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "type": whenFalsy(field(query, "type"), () => "new"),
    "year": whenFalsy(field(query, "year"), () => wireYear(date)),
    "month": whenFalsy(
      field(query, "month"),
      () => wireAdd(wireMonth(date), 1),
    ),
    "total": false,
    "rcmd": true,
  };
  return context.request(
    "/api/discovery/new/albums/area",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _topArtists(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 50),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "total": true,
  };
  return context.request(
    "/api/artist/top",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _topList(ModuleContext context, Json query) async {
  if (truth(field(query, "idx"))) {
    return <String, dynamic>{
      "status": 500,
      "body": <String, dynamic>{"code": 500, "msg": "不支持此方式调用,只支持id调用"},
    };
  }
  dynamic data = <String, dynamic>{
    "id": field(query, "id"),
    "n": "500",
    "s": "0",
  };
  return context.request(
    "/api/playlist/v4/detail",
    data,
    requestOptions(query),
  );
}

Future<Json> _topMv(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "area": whenFalsy(field(query, "area"), () => ""),
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "total": true,
  };
  return context.request(
    "/api/mv/toplist",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _topPlaylist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "cat": whenFalsy(field(query, "cat"), () => "全部"),
    "order": whenFalsy(field(query, "order"), () => "hot"),
    "limit": whenFalsy(field(query, "limit"), () => 50),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "total": true,
  };
  dynamic res = (await context.request(
    "/api/playlist/list",
    data,
    requestOptions(query, "weapi"),
  ));
  dynamic result = wireReplace(
    wireJson(res),
    RegExp("avatarImgId_str"),
    "avatarImgIdStr",
  );
  return decodeWireJson(result);
}

Future<Json> _topPlaylistHighquality(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "cat": whenFalsy(field(query, "cat"), () => "全部"),
    "limit": whenFalsy(field(query, "limit"), () => 50),
    "lasttime": whenFalsy(field(query, "before"), () => 0),
    "total": true,
  };
  return context.request(
    "/api/playlist/highquality/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _topSong(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "areaId": whenFalsy(field(query, "type"), () => 0),
    "total": true,
  };
  return context.request(
    "/api/v1/discovery/new/songs",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _topicDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"actid": field(query, "actid")};
  return context.request(
    "/api/act/detail",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _topicDetailEventHot(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"actid": field(query, "actid")};
  return context.request(
    "/api/act/event/hot",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _topicSublist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 50),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "total": true,
  };
  return context.request(
    "/api/topic/sublist",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _toplist(ModuleContext context, Json query) async {
  return context.request(
    "/api/toplist",
    <String, dynamic>{},
    requestOptions(query),
  );
}

Future<Json> _toplistArtist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "type": whenFalsy(field(query, "type"), () => 1),
    "limit": 100,
    "offset": 0,
    "total": true,
  };
  return context.request(
    "/api/toplist/artist",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _toplistDetail(ModuleContext context, Json query) async {
  return context.request(
    "/api/toplist/detail",
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _toplistDetailV2(ModuleContext context, Json query) async {
  return context.request(
    "/api/toplist/detail/v2",
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _ugcAlbumGet(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"albumId": field(query, "id")};
  return context.request("/api/rep/ugc/album/get", data, requestOptions(query));
}

Future<Json> _ugcArtistGet(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"artistId": field(query, "id")};
  return context.request(
    "/api/rep/ugc/artist/get",
    data,
    requestOptions(query),
  );
}

Future<Json> _ugcArtistSearch(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "keyword": field(query, "keyword"),
    "limit": whenFalsy(field(query, "limit"), () => 40),
  };
  return context.request(
    "/api/rep/ugc/artist/search",
    data,
    requestOptions(query),
  );
}

Future<Json> _ugcDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "auditStatus": whenFalsy(field(query, "auditStatus"), () => ""),
    "limit": whenFalsy(field(query, "limit"), () => 10),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "order": whenFalsy(field(query, "order"), () => "desc"),
    "sortBy": whenFalsy(field(query, "sortBy"), () => "createTime"),
    "type": whenFalsy(field(query, "type"), () => 1),
  };
  return context.request(
    "/api/rep/ugc/detail",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _ugcMvGet(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"mvId": field(query, "id")};
  return context.request("/api/rep/ugc/mv/get", data, requestOptions(query));
}

Future<Json> _ugcSongGet(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"songId": field(query, "id")};
  return context.request("/api/rep/ugc/song/get", data, requestOptions(query));
}

Future<Json> _ugcUserDevote(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/rep/ugc/user/devote",
    data,
    requestOptions(query),
  );
}

Future<Json> _userAccount(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/nuser/account/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _userAudio(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"userId": field(query, "uid")};
  return context.request(
    "/api/djradio/get/byuser",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _userBinding(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    ["/api/v1/user/bindings/", wireString(field(query, "uid"))].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _userBindingcellphone(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "phone": field(query, "phone"),
    "countrycode": whenFalsy(field(query, "countrycode"), () => "86"),
    "captcha": field(query, "captcha"),
    "password": (truth(field(query, "password"))
        ? wireString(wireMd5(field(query, "password")))
        : ""),
  };
  return context.request(
    "/api/user/bindingCellphone",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _userCloud(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request(
    "/api/v1/cloud/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _userCloudDel(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "songIds": <dynamic>[field(query, "id")],
  };
  return context.request(
    "/api/cloud/del",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _userCloudDetail(ModuleContext context, Json query) async {
  dynamic id = wireSplit(
    wireReplace(field(query, "id"), RegExp("\\s"), ""),
    ",",
  );
  dynamic data = <String, dynamic>{"songIds": id};
  return context.request(
    "/api/v1/cloud/get/byids",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _userCommentHistory(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "compose_reminder": "true",
    "compose_hot_comment": "true",
    "limit": whenFalsy(field(query, "limit"), () => 10),
    "user_id": field(query, "uid"),
    "time": whenFalsy(field(query, "time"), () => 0),
  };
  return context.request(
    "/api/comment/user/comment/history",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _userDetail(ModuleContext context, Json query) async {
  dynamic res = (await context.request(
    ["/api/v1/user/detail/", wireString(field(query, "uid"))].join(),
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  ));
  dynamic result = wireReplace(
    wireJson(res),
    RegExp("avatarImgId_str"),
    "avatarImgIdStr",
  );
  return decodeWireJson(result);
}

Future<Json> _userDetailNew(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "all": "true",
    "userId": field(query, "uid"),
  };
  dynamic res = (await context.request(
    ["/api/w/v1/user/detail/", wireString(field(query, "uid"))].join(),
    data,
    requestOptions(query, "eapi"),
  ));
  return res;
}

Future<Json> _userDj(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request(
    ["/api/dj/program/", wireString(field(query, "uid"))].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _userEvent(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "getcounts": true,
    "time": whenAbsent(field(query, "lasttime"), () => (-wireNumber(1))),
    "limit": whenAbsent(field(query, "limit"), () => 30),
    "total": false,
    "fromRN": "true",
  };
  return context.request(
    ["/api/event/get/", wireString(field(query, "uid"))].join(),
    data,
    requestOptions(query),
  );
}

Future<Json> _userFollowMixed(ModuleContext context, Json query) async {
  dynamic size = whenFalsy(field(query, "size"), () => 30);
  dynamic cursor = whenFalsy(field(query, "cursor"), () => 0);
  dynamic scene = whenFalsy(field(query, "scene"), () => 0);
  dynamic data = <String, dynamic>{
    "authority": "false",
    "page": wireJson(<String, dynamic>{"size": size, "cursor": cursor}),
    "scene": scene,
    "size": size,
    "sortType": "0",
  };
  return context.request(
    "/api/user/follow/users/mixed/get/v2",
    data,
    requestOptions(query),
  );
}

Future<Json> _userFolloweds(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "userId": field(query, "uid"),
    "time": "0",
    "limit": whenFalsy(field(query, "limit"), () => 20),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "getcounts": "true",
  };
  return context.request(
    ["/api/user/getfolloweds/", wireString(field(query, "uid"))].join(),
    data,
    requestOptions(query),
  );
}

Future<Json> _userFollows(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "order": true,
  };
  return context.request(
    ["/api/user/getfollows/", wireString(field(query, "uid"))].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _userLevel(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/user/level",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _userMedal(ModuleContext context, Json query) async {
  return context.request("/api/medal/user/page", <String, dynamic>{
    "uid": field(query, "uid"),
  }, requestOptions(query));
}

Future<Json> _userMutualfollowGet(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"friendid": field(query, "uid")};
  return context.request(
    "/api/user/mutualfollow/get",
    data,
    requestOptions(query),
  );
}

Future<Json> _userPlaylist(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "uid": field(query, "uid"),
    "limit": whenFalsy(field(query, "limit"), () => 30),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "includeVideo": true,
  };
  return context.request(
    "/api/user/playlist",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _userPlaylistCollect(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => "100"),
    "offset": whenFalsy(field(query, "offset"), () => "0"),
    "userId": field(query, "uid"),
    "isWebview": "true",
    "includeRedHeart": "true",
    "includeTop": "true",
  };
  return context.request(
    "/api/user/playlist/collect",
    data,
    requestOptions(query),
  );
}

Future<Json> _userPlaylistCreate(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => "100"),
    "offset": whenFalsy(field(query, "offset"), () => "0"),
    "userId": field(query, "uid"),
    "isWebview": "true",
    "includeRedHeart": "true",
    "includeTop": "true",
  };
  return context.request(
    "/api/user/playlist/create",
    data,
    requestOptions(query),
  );
}

Future<Json> _userRecord(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "uid": field(query, "uid"),
    "type": whenFalsy(field(query, "type"), () => 0),
  };
  return context.request(
    "/api/v1/play/record",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _userReplacephone(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "phone": field(query, "phone"),
    "captcha": field(query, "captcha"),
    "oldcaptcha": field(query, "oldcaptcha"),
    "countrycode": whenFalsy(field(query, "countrycode"), () => "86"),
  };
  return context.request(
    "/api/user/replaceCellphone",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _userSocialStatus(ModuleContext context, Json query) async {
  return context.request("/api/social/user/status", <String, dynamic>{
    "visitorId": field(query, "uid"),
  }, requestOptions(query));
}

Future<Json> _userSocialStatusEdit(ModuleContext context, Json query) async {
  return context.request("/api/social/user/status/edit", <String, dynamic>{
    "content": wireJson(<String, dynamic>{
      "type": field(query, "type"),
      "iconUrl": field(query, "iconUrl"),
      "content": field(query, "content"),
      "actionUrl": field(query, "actionUrl"),
    }),
  }, requestOptions(query));
}

Future<Json> _userSocialStatusRcmd(ModuleContext context, Json query) async {
  return context.request(
    "/api/social/user/status/rcmd",
    <String, dynamic>{},
    requestOptions(query),
  );
}

Future<Json> _userSocialStatusSupport(ModuleContext context, Json query) async {
  return context.request(
    "/api/social/user/status/support",
    <String, dynamic>{},
    requestOptions(query),
  );
}

Future<Json> _userSubcount(ModuleContext context, Json query) async {
  return context.request(
    "/api/subcount",
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _userUpdate(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "birthday": field(query, "birthday"),
    "city": field(query, "city"),
    "gender": field(query, "gender"),
    "nickname": field(query, "nickname"),
    "province": field(query, "province"),
    "signature": field(query, "signature"),
  };
  return context.request(
    "/api/user/profile/update",
    data,
    requestOptions(query),
  );
}

Future<Json> _verifyQrcodestatus(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"qrCode": field(query, "qr")};
  dynamic res = (await context.request(
    "/api/frontrisk/verify/qrcodestatus",
    data,
    requestOptions(query, "weapi"),
  ));
  return res;
}

Future<Json> _videoCategoryList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "total": "true",
    "limit": whenFalsy(field(query, "limit"), () => 99),
  };
  return context.request(
    "/api/cloudvideo/category/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _videoDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    "/api/cloudvideo/v1/video/detail",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _videoDetailInfo(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "threadid": ["R_VI_62_", wireString(field(query, "vid"))].join(),
    "composeliked": true,
  };
  return context.request(
    "/api/comment/commentthread/info",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _videoGroup(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "groupId": field(query, "id"),
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "need_preview_url": "true",
    "total": true,
  };
  return context.request(
    "/api/videotimeline/videogroup/otherclient/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _videoGroupList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/cloudvideo/group/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _videoSub(ModuleContext context, Json query) async {
  query["t"] = (truth(wireEqual(field(query, "t"), 1)) ? "sub" : "unsub");
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    ["/api/cloudvideo/video/", wireString(field(query, "t"))].join(),
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _videoTimelineAll(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "groupId": 0,
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "need_preview_url": "true",
    "total": true,
  };
  return context.request(
    "/api/videotimeline/otherclient/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _videoTimelineRecommend(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "filterLives": "[]",
    "withProgramInfo": "true",
    "needUrl": "1",
    "resolution": "480",
  };
  return context.request(
    "/api/videotimeline/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _videoUrl(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "ids": wireAdd(wireAdd("[\"", field(query, "id")), "\"]"),
    "resolution": whenFalsy(field(query, "res"), () => 1080),
  };
  return context.request(
    "/api/cloudvideo/playurl",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _vipGrowthpoint(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/vipnewcenter/app/level/growhpoint/basic",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _vipGrowthpointDetails(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 20),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request(
    "/api/vipnewcenter/app/level/growth/details",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _vipGrowthpointGet(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"taskIds": field(query, "ids")};
  return context.request(
    "/api/vipnewcenter/app/level/task/reward/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _vipGrowthpointGetall(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/vipnewcenter/app/level/task/reward/getall",
    data,
    requestOptions(query, "xeapi"),
  );
}

Future<Json> _vipInfo(ModuleContext context, Json query) async {
  return context.request(
    "/api/music-vip-membership/front/vip/info",
    <String, dynamic>{"userId": whenFalsy(field(query, "uid"), () => "")},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _vipInfoV2(ModuleContext context, Json query) async {
  return context.request(
    "/api/music-vip-membership/client/vip/info",
    <String, dynamic>{"userId": whenFalsy(field(query, "uid"), () => "")},
    requestOptions(query, "weapi"),
  );
}

Future<Json> _vipSign(ModuleContext context, Json query) async {
  dynamic results = <String, dynamic>{};
  dynamic taskSign = (await context.request(
    "/api/vip-center-bff/task/sign",
    <String, dynamic>{},
    requestOptions(query, "weapi"),
  ));
  results["taskSign"] = field(taskSign, "body");
  dynamic checkinDetail = (await context.request(
    "/api/vipnewcenter/app/level/user/checkin/history/detail",
    <String, dynamic>{"signDayTime": context.millis(), "type": 1},
    requestOptions(query, "eapi"),
  ));
  results["checkinDetail"] = field(checkinDetail, "body");
  dynamic signed = whenTruthy(
    (wireNumber(field(field(results, "taskSign"), "code")) == 200),
    () => (wireNumber(field(field(results, "checkinDetail"), "code")) == 200),
  );
  return <String, dynamic>{
    "body": <String, dynamic>{
      "code": 200,
      ...asFields(results),
      "signed": signed,
      "message": (truth(signed) ? "黑胶乐签打卡成功" : "黑胶乐签打卡失败"),
    },
    "cookie": field(taskSign, "cookie"),
    "status": 200,
  };
}

Future<Json> _vipSignDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "signDayTime": field(query, "timestamp"),
    "type": "1",
  };
  return context.request(
    "/api/vipnewcenter/app/level/user/checkin/history/detail",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _vipSignHistory(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "type": whenFalsy(field(query, "type"), () => "0"),
  };
  return context.request(
    "/api/vipnewcenter/app/minidesk/music/sign/pc",
    data,
    requestOptions(query, "eapi"),
  );
}

Future<Json> _vipSignInfo(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/vipnewcenter/app/user/sign/info",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _vipTasks(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/vipnewcenter/app/level/task/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _vipTasksV1(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "taskType": "app_vip_task_center",
    "userId": field(query, "id"),
  };
  return context.request(
    "/api/middle/vip/mission/user/progress/list",
    data,
    requestOptions(query, "xeapi"),
  );
}

Future<Json> _vipTimemachine(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  if (truth(
    whenTruthy(field(query, "startTime"), () => field(query, "endTime")),
  )) {
    data["startTime"] = field(query, "startTime");
    data["endTime"] = field(query, "endTime");
    data["type"] = 1;
    data["limit"] = whenFalsy(field(query, "limit"), () => 60);
  }
  return context.request(
    "/api/vipmusic/newrecord/weekflow",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _voiceDelete(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"ids": field(query, "ids")};
  return context.request(
    "/api/content/voice/delete",
    data,
    requestOptions(query),
  );
}

Future<Json> _voiceDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    "/api/voice/workbench/voice/detail",
    data,
    requestOptions(query),
  );
}

Future<Json> _voiceLyric(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"programId": field(query, "id")};
  return context.request("/api/voice/lyric/get", data, requestOptions(query));
}

Future<Json> _voicelistDetail(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{"id": field(query, "id")};
  return context.request(
    "/api/voice/workbench/voicelist/detail",
    data,
    requestOptions(query),
  );
}

Future<Json> _voicelistList(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => "200"),
    "offset": whenFalsy(field(query, "offset"), () => "0"),
    "voiceListId": field(query, "voiceListId"),
  };
  return context.request(
    "/api/voice/workbench/voices/by/voicelist",
    data,
    requestOptions(query),
  );
}

Future<Json> _voicelistListSearch(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => "200"),
    "offset": whenFalsy(field(query, "offset"), () => "0"),
    "name": whenFalsy(field(query, "name"), () => null),
    "displayStatus": whenFalsy(field(query, "displayStatus"), () => null),
    "type": whenFalsy(field(query, "type"), () => null),
    "voiceFeeType": whenFalsy(field(query, "voiceFeeType"), () => null),
    "radioId": field(query, "voiceListId"),
  };
  return context.request(
    "/api/voice/workbench/voice/list",
    data,
    requestOptions(query),
  );
}

Future<Json> _voicelistMyCreated(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 20),
  };
  return context.request(
    "/api/social/my/created/voicelist/v1",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _voicelistSearch(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "keyword": whenFalsy(field(query, "keyword"), () => ""),
    "scene": "normal",
    "limit": whenFalsy(field(query, "limit"), () => "10"),
    "offset": whenFalsy(field(query, "offset"), () => "30"),
    "e_r": true,
  };
  return context.request(
    "/api/search/voicelist/get",
    data,
    requestOptions(query),
  );
}

Future<Json> _voicelistTrans(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => "200"),
    "offset": whenFalsy(field(query, "offset"), () => "0"),
    "radioId": whenFalsy(field(query, "radioId"), () => null),
    "programId": whenFalsy(field(query, "programId"), () => "0"),
    "position": whenFalsy(field(query, "position"), () => "1"),
  };
  return context.request(
    "/api/voice/workbench/radio/program/trans",
    data,
    requestOptions(query),
  );
}

Future<Json> _weblog(ModuleContext context, Json query) async {
  return context.request(
    "/api/feedback/weblog",
    whenFalsy(field(query, "data"), () => <String, dynamic>{}),
    requestOptions(query, "weapi"),
  );
}

Future<Json> _yunbei(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/point/signed/get",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _yunbeiExpense(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 10),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request("/api/point/expense", data, requestOptions(query));
}

Future<Json> _yunbeiInfo(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/v1/user/info",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _yunbeiRcmdSong(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "songId": field(query, "id"),
    "reason": whenFalsy(field(query, "reason"), () => "好歌献给你"),
    "scene": "",
    "fromUserId": (-wireNumber(1)),
    "yunbeiNum": whenFalsy(field(query, "yunbeiNum"), () => 10),
  };
  return context.request(
    "/api/yunbei/rcmd/song/submit",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _yunbeiRcmdSongHistory(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "page": wireJson(<String, dynamic>{
      "size": whenFalsy(field(query, "size"), () => 20),
      "cursor": whenFalsy(field(query, "cursor"), () => ""),
    }),
  };
  return context.request(
    "/api/yunbei/rcmd/song/history/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _yunbeiReceipt(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "limit": whenFalsy(field(query, "limit"), () => 10),
    "offset": whenFalsy(field(query, "offset"), () => 0),
  };
  return context.request("/api/point/receipt", data, requestOptions(query));
}

Future<Json> _yunbeiSign(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/pointmall/user/sign",
    data,
    requestOptions(query, "xeapi", "v3"),
  );
}

Future<Json> _yunbeiTaskFinish(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "userTaskId": field(query, "userTaskId"),
    "depositCode": whenFalsy(field(query, "depositCode"), () => "0"),
  };
  return context.request(
    "/api/usertool/task/point/receive",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _yunbeiTaskFinishV1(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "yunbeiAmount": whenFalsy(field(query, "yunbeiAmount"), () => 150),
  };
  return context.request(
    "/api/ad/power/yunbei/distribution/create",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _yunbeiTaskListV1(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/ad/power/yunbei/distribution/list",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _yunbeiTaskRecommendSong(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{
    "offset": whenFalsy(field(query, "offset"), () => 0),
    "limit": whenFalsy(field(query, "limit"), () => 10),
  };
  return context.request(
    "/api/ad/power/yunbei/distribution/recommend/song",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _yunbeiTasks(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/usertool/task/list/all",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _yunbeiTasksTodo(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/usertool/task/todo/query",
    data,
    requestOptions(query, "weapi"),
  );
}

Future<Json> _yunbeiToday(ModuleContext context, Json query) async {
  dynamic data = <String, dynamic>{};
  return context.request(
    "/api/point/today/get",
    data,
    requestOptions(query, "weapi"),
  );
}
