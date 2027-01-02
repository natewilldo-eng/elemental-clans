extends "res://tests/base_test.gd"

## Golden values: these pin TerrainGenerator output for every supported terrain version, so nobody
## changes existing worlds by accident. When you add a terrain version, ADD its values here; never
## change an older version's (those worlds exist on players' PCs).
## (Values were produced by Godot 4.4.1's FastNoiseLite; a new Godot version could change them,
## which is itself something you want to find out immediately.)
const SAMPLE_POINTS := [[0, 0], [100, -50], [-300, 421], [17, 17], [5000, 5000]]
## version -> {"heights": {seed: heights at SAMPLE_POINTS}, "blocks": {seed: _fingerprint(seed)}}, and
## from version 4 "grove_blocks": {seed: _fingerprint(seed) around the first grove}, from version 6 "places":
## {_place() id: _fingerprint(12345) there}.
const GOLDEN := {
	3: {
		"heights": {12345: [28, 24, 27, 31, 28], 777: [28, 26, 31, 27, 30]},
		"blocks": {12345: "4486bcc65e8b4371105fbc36a6c4ebef4c3bda897d83b6fda6b3c6275db7d347",
			777: "59ba7248793428206bedeeddc1a769f9d11ed03c3c87660ff464b7b198d129b3"},
	},
	4: {
		"heights": {12345: [28, 24, 27, 31, 28], 777: [28, 26, 31, 27, 30]},
		"blocks": {12345: "1d32dbc801511ff714ec308200ead5bc1e8570576fbfab30252b9d7d5eb370b3",
			777: "80572d62acd0a350a3bfa570d8ed08f80ea1f2c9cb5d6c534585cca7476b2fc1"},
		"grove_blocks": {12345: "cc5a09563aa44644e07f5b7c22f7c2ed0ecdcb3e1930e8edd097a267c21dc515",
			777: "6cbc9a8a92ce56fc5c0b72a0f122e4c9af1d72e325186f2c60e4773a0d3f3e6c"},
	},
	5: {
		"heights": {12345: [28, 24, 27, 31, 28], 777: [28, 26, 31, 27, 16]},
		"blocks": {12345: "38577c658c7f471ce944551482fd8e155473cf5805f27777cf38cce3cb4fde74",
			777: "c84201716ac5241f26af2452d30e14de266da365768f1b2085f3035586e65bc2"},
		"grove_blocks": {12345: "664d1a78cda1f09f31f20d48ffad19bad5276e47f20311d2d913f45540cc4cf0",
			777: "e3e4a2a36b97091a8226ed197d206a9da5209246f8a6daf80fff6ed0d2631859"},
	},
	6: {
		"heights": {12345: [28, 24, 17, 31, 28], 777: [28, 26, 10, 27, 16]},
		"blocks": {12345: "2b86223f885c224c4b204b047ae8a7b6506cea504bbb296cd9e5b355ec4b4018",
			777: "6bbcd0f84e5df3254a18b5a76999622ed454980594d68097f0dd4ef01c0e14b1"},
		"grove_blocks": {12345: "a68da226ae258404544946da46338ba5f41ab05468efd56d20b85fee7140d610",
			777: "4494330432ce5f054a01f8445063701b34fe7cfe97cb3a5a6b647240b40b41e8"},
		"places": {"ruinwood": "d8739e2b1d357d90809a87b5dcd52711187e2de9c4933c3a1f28fb07335de694",
			"highlands": "9662c487d4ad8d0b85b062ff44f8163d4a03118e3bdfd4105407a34fff2ea0e9",
			"shore": "4914991abdc73e63fad9e49042df38701f46c78f69673e5557396a52355fef8d",
			"island": "860cbd000a66f71d3c6cece7ab4cb7352811827615c1957a7d3355125478b66c"},
	},
	7: {  # (only adds lighthouses and grottoes: the rest is version 6's)
		"heights": {12345: [28, 24, 17, 31, 28], 777: [28, 26, 10, 27, 16]},
		"blocks": {12345: "2b86223f885c224c4b204b047ae8a7b6506cea504bbb296cd9e5b355ec4b4018",
			777: "6bbcd0f84e5df3254a18b5a76999622ed454980594d68097f0dd4ef01c0e14b1"},
		"grove_blocks": {12345: "a68da226ae258404544946da46338ba5f41ab05468efd56d20b85fee7140d610",
			777: "4494330432ce5f054a01f8445063701b34fe7cfe97cb3a5a6b647240b40b41e8"},
		"places": {"ruinwood": "d8739e2b1d357d90809a87b5dcd52711187e2de9c4933c3a1f28fb07335de694",
			"highlands": "9662c487d4ad8d0b85b062ff44f8163d4a03118e3bdfd4105407a34fff2ea0e9",
			"shore": "ae85d186c9f69284d173aaebdfb28cacd68af1bf841f6a83622dc2a12597e50f",
			"island": "860cbd000a66f71d3c6cece7ab4cb7352811827615c1957a7d3355125478b66c",
			"lighthouse": "e1b9708bf0534444f7b14234058f05a0332f0954314d245d1e8d43f66ca4f09b",
			"grotto": "4ac3aa841de20e4ac8a792a681307be002ef1e63ff556d5e0087aa7675af21b8"},
	},
	8: {  # (version 7 with villages)
		"heights": {12345: [28, 24, 17, 31, 28], 777: [28, 26, 10, 27, 16]},
		"blocks": {12345: "2b86223f885c224c4b204b047ae8a7b6506cea504bbb296cd9e5b355ec4b4018",
			777: "6bbcd0f84e5df3254a18b5a76999622ed454980594d68097f0dd4ef01c0e14b1"},
		"grove_blocks": {12345: "a68da226ae258404544946da46338ba5f41ab05468efd56d20b85fee7140d610",
			777: "4494330432ce5f054a01f8445063701b34fe7cfe97cb3a5a6b647240b40b41e8"},
		"places": {"ruinwood": "d8739e2b1d357d90809a87b5dcd52711187e2de9c4933c3a1f28fb07335de694",
			"highlands": "9662c487d4ad8d0b85b062ff44f8163d4a03118e3bdfd4105407a34fff2ea0e9",
			"shore": "ae85d186c9f69284d173aaebdfb28cacd68af1bf841f6a83622dc2a12597e50f",
			"island": "860cbd000a66f71d3c6cece7ab4cb7352811827615c1957a7d3355125478b66c",
			"lighthouse": "e1b9708bf0534444f7b14234058f05a0332f0954314d245d1e8d43f66ca4f09b",
			"grotto": "4ac3aa841de20e4ac8a792a681307be002ef1e63ff556d5e0087aa7675af21b8", "village": "ae56dd41aced49d055e3fe2fb2d43df8c336cf25fc26902beb167ff9977c7597"},
	},
	9: {  # (version 8 with the catacombs: only the old city differs)
		"heights": {12345: [28, 24, 17, 31, 28], 777: [28, 26, 10, 27, 16]},
		"blocks": {12345: "2b86223f885c224c4b204b047ae8a7b6506cea504bbb296cd9e5b355ec4b4018",
			777: "6bbcd0f84e5df3254a18b5a76999622ed454980594d68097f0dd4ef01c0e14b1"},
		"grove_blocks": {12345: "a68da226ae258404544946da46338ba5f41ab05468efd56d20b85fee7140d610",
			777: "4494330432ce5f054a01f8445063701b34fe7cfe97cb3a5a6b647240b40b41e8"},
		"places": {"ruinwood": "d392dfd388c5b295c5c9970e1a0697dc5cc03c4a209f37098398aa67f69b74fb",
			"highlands": "9662c487d4ad8d0b85b062ff44f8163d4a03118e3bdfd4105407a34fff2ea0e9",
			"shore": "ae85d186c9f69284d173aaebdfb28cacd68af1bf841f6a83622dc2a12597e50f",
			"island": "860cbd000a66f71d3c6cece7ab4cb7352811827615c1957a7d3355125478b66c",
			"lighthouse": "e1b9708bf0534444f7b14234058f05a0332f0954314d245d1e8d43f66ca4f09b",
			"grotto": "4ac3aa841de20e4ac8a792a681307be002ef1e63ff556d5e0087aa7675af21b8", "village": "ae56dd41aced49d055e3fe2fb2d43df8c336cf25fc26902beb167ff9977c7597"},
	},
	10: {  # (version 9 with the mazes: only they differ)
		"heights": {12345: [28, 24, 17, 31, 28], 777: [28, 26, 10, 27, 16]},
		"blocks": {12345: "2b86223f885c224c4b204b047ae8a7b6506cea504bbb296cd9e5b355ec4b4018",
			777: "6bbcd0f84e5df3254a18b5a76999622ed454980594d68097f0dd4ef01c0e14b1"},
		"grove_blocks": {12345: "a68da226ae258404544946da46338ba5f41ab05468efd56d20b85fee7140d610",
			777: "4494330432ce5f054a01f8445063701b34fe7cfe97cb3a5a6b647240b40b41e8"},
		"places": {"ruinwood": "d392dfd388c5b295c5c9970e1a0697dc5cc03c4a209f37098398aa67f69b74fb",
			"highlands": "9662c487d4ad8d0b85b062ff44f8163d4a03118e3bdfd4105407a34fff2ea0e9",
			"shore": "ae85d186c9f69284d173aaebdfb28cacd68af1bf841f6a83622dc2a12597e50f",
			"island": "860cbd000a66f71d3c6cece7ab4cb7352811827615c1957a7d3355125478b66c",
			"lighthouse": "e1b9708bf0534444f7b14234058f05a0332f0954314d245d1e8d43f66ca4f09b",
			"grotto": "4ac3aa841de20e4ac8a792a681307be002ef1e63ff556d5e0087aa7675af21b8", "village": "ae56dd41aced49d055e3fe2fb2d43df8c336cf25fc26902beb167ff9977c7597",
			"maze": "93eb2142508f39987013fecd38052bb20ba1385af630e9263ed66c45f5f087bb"},
	},
	11: {  # (version 10 with the caves: only they differ)
		"heights": {12345: [28, 24, 17, 31, 28], 777: [28, 26, 10, 27, 16]},
		"blocks": {12345: "2b86223f885c224c4b204b047ae8a7b6506cea504bbb296cd9e5b355ec4b4018",
			777: "6bbcd0f84e5df3254a18b5a76999622ed454980594d68097f0dd4ef01c0e14b1"},
		"grove_blocks": {12345: "a68da226ae258404544946da46338ba5f41ab05468efd56d20b85fee7140d610",
			777: "4494330432ce5f054a01f8445063701b34fe7cfe97cb3a5a6b647240b40b41e8"},
		"places": {"ruinwood": "d392dfd388c5b295c5c9970e1a0697dc5cc03c4a209f37098398aa67f69b74fb",
			"highlands": "9662c487d4ad8d0b85b062ff44f8163d4a03118e3bdfd4105407a34fff2ea0e9",
			"shore": "ae85d186c9f69284d173aaebdfb28cacd68af1bf841f6a83622dc2a12597e50f",
			"island": "860cbd000a66f71d3c6cece7ab4cb7352811827615c1957a7d3355125478b66c",
			"lighthouse": "e1b9708bf0534444f7b14234058f05a0332f0954314d245d1e8d43f66ca4f09b",
			"grotto": "4ac3aa841de20e4ac8a792a681307be002ef1e63ff556d5e0087aa7675af21b8", "village": "ae56dd41aced49d055e3fe2fb2d43df8c336cf25fc26902beb167ff9977c7597",
			"maze": "93eb2142508f39987013fecd38052bb20ba1385af630e9263ed66c45f5f087bb", "cave": "d498209549ca93844718ebab0cf3f940a99ca03e96764bd83ba258b0a9ee84b4"},
	},
	12: {  # (version 11 with ore deep in the rock, below what is sampled here: test_ores.gd)
		"heights": {12345: [28, 24, 17, 31, 28], 777: [28, 26, 10, 27, 16]},
		"blocks": {12345: "2b86223f885c224c4b204b047ae8a7b6506cea504bbb296cd9e5b355ec4b4018",
			777: "6bbcd0f84e5df3254a18b5a76999622ed454980594d68097f0dd4ef01c0e14b1"},
		"grove_blocks": {12345: "a68da226ae258404544946da46338ba5f41ab05468efd56d20b85fee7140d610",
			777: "4494330432ce5f054a01f8445063701b34fe7cfe97cb3a5a6b647240b40b41e8"},
		"places": {"ruinwood": "d392dfd388c5b295c5c9970e1a0697dc5cc03c4a209f37098398aa67f69b74fb",
			"highlands": "9662c487d4ad8d0b85b062ff44f8163d4a03118e3bdfd4105407a34fff2ea0e9",
			"shore": "ae85d186c9f69284d173aaebdfb28cacd68af1bf841f6a83622dc2a12597e50f",
			"island": "860cbd000a66f71d3c6cece7ab4cb7352811827615c1957a7d3355125478b66c",
			"lighthouse": "e1b9708bf0534444f7b14234058f05a0332f0954314d245d1e8d43f66ca4f09b",
			"grotto": "4ac3aa841de20e4ac8a792a681307be002ef1e63ff556d5e0087aa7675af21b8", "village": "ae56dd41aced49d055e3fe2fb2d43df8c336cf25fc26902beb167ff9977c7597",
			"maze": "93eb2142508f39987013fecd38052bb20ba1385af630e9263ed66c45f5f087bb", "cave": "d498209549ca93844718ebab0cf3f940a99ca03e96764bd83ba258b0a9ee84b4"},
	},
	13: {  # (version 12 with the Hollow King's halls deep under the old cities: test_king.gd)
		"heights": {12345: [28, 24, 17, 31, 28], 777: [28, 26, 10, 27, 16]},
		"blocks": {12345: "2b86223f885c224c4b204b047ae8a7b6506cea504bbb296cd9e5b355ec4b4018",
			777: "6bbcd0f84e5df3254a18b5a76999622ed454980594d68097f0dd4ef01c0e14b1"},
		"grove_blocks": {12345: "a68da226ae258404544946da46338ba5f41ab05468efd56d20b85fee7140d610",
			777: "4494330432ce5f054a01f8445063701b34fe7cfe97cb3a5a6b647240b40b41e8"},
		"places": {"ruinwood": "d392dfd388c5b295c5c9970e1a0697dc5cc03c4a209f37098398aa67f69b74fb",
			"highlands": "9662c487d4ad8d0b85b062ff44f8163d4a03118e3bdfd4105407a34fff2ea0e9",
			"shore": "ae85d186c9f69284d173aaebdfb28cacd68af1bf841f6a83622dc2a12597e50f",
			"island": "860cbd000a66f71d3c6cece7ab4cb7352811827615c1957a7d3355125478b66c",
			"lighthouse": "e1b9708bf0534444f7b14234058f05a0332f0954314d245d1e8d43f66ca4f09b",
			"grotto": "4ac3aa841de20e4ac8a792a681307be002ef1e63ff556d5e0087aa7675af21b8", "village": "ae56dd41aced49d055e3fe2fb2d43df8c336cf25fc26902beb167ff9977c7597",
			"maze": "93eb2142508f39987013fecd38052bb20ba1385af630e9263ed66c45f5f087bb", "cave": "d498209549ca93844718ebab0cf3f940a99ca03e96764bd83ba258b0a9ee84b4"},
	},
	14: {  # (version 13 with Lightspire in the middle of the first sea: test_lightspire.gd)
		"heights": {12345: [28, 24, 17, 31, 28], 777: [28, 26, 20, 27, 16]},
		"blocks": {12345: "2b86223f885c224c4b204b047ae8a7b6506cea504bbb296cd9e5b355ec4b4018",
			777: "6bbcd0f84e5df3254a18b5a76999622ed454980594d68097f0dd4ef01c0e14b1"},
		"grove_blocks": {12345: "a68da226ae258404544946da46338ba5f41ab05468efd56d20b85fee7140d610",
			777: "4494330432ce5f054a01f8445063701b34fe7cfe97cb3a5a6b647240b40b41e8"},
		"places": {"ruinwood": "d392dfd388c5b295c5c9970e1a0697dc5cc03c4a209f37098398aa67f69b74fb",
			"highlands": "9662c487d4ad8d0b85b062ff44f8163d4a03118e3bdfd4105407a34fff2ea0e9",
			"shore": "8e1af641ba604a31c3d0b8ba00b1dfc478caaab5863b3b6e1716fee0338f1e60",
			"island": "860cbd000a66f71d3c6cece7ab4cb7352811827615c1957a7d3355125478b66c",
			"lighthouse": "19f6367d5743eb52398d5634baa612ee719984e36df64de924fae1d2f5c383be",
			"grotto": "4ac3aa841de20e4ac8a792a681307be002ef1e63ff556d5e0087aa7675af21b8", "village": "ae56dd41aced49d055e3fe2fb2d43df8c336cf25fc26902beb167ff9977c7597",
			"maze": "93eb2142508f39987013fecd38052bb20ba1385af630e9263ed66c45f5f087bb", "cave": "d498209549ca93844718ebab0cf3f940a99ca03e96764bd83ba258b0a9ee84b4",
			"lightspire": "05838bfb6f40d94096ca3110f3234c76ed49348dae20bf9f0c7710c321962baf"},
	},
	15: {  # (version 14 with the Storm Isles in the air: test_storm_isles.gd)
		"heights": {12345: [28, 24, 17, 31, 28], 777: [28, 26, 20, 27, 16]},
		"blocks": {12345: "2b86223f885c224c4b204b047ae8a7b6506cea504bbb296cd9e5b355ec4b4018",
			777: "6bbcd0f84e5df3254a18b5a76999622ed454980594d68097f0dd4ef01c0e14b1"},
		"grove_blocks": {12345: "a68da226ae258404544946da46338ba5f41ab05468efd56d20b85fee7140d610",
			777: "4494330432ce5f054a01f8445063701b34fe7cfe97cb3a5a6b647240b40b41e8"},
		"places": {"ruinwood": "d392dfd388c5b295c5c9970e1a0697dc5cc03c4a209f37098398aa67f69b74fb",
			"highlands": "9662c487d4ad8d0b85b062ff44f8163d4a03118e3bdfd4105407a34fff2ea0e9",
			"shore": "8e1af641ba604a31c3d0b8ba00b1dfc478caaab5863b3b6e1716fee0338f1e60",
			"island": "860cbd000a66f71d3c6cece7ab4cb7352811827615c1957a7d3355125478b66c",
			"lighthouse": "19f6367d5743eb52398d5634baa612ee719984e36df64de924fae1d2f5c383be",
			"grotto": "4ac3aa841de20e4ac8a792a681307be002ef1e63ff556d5e0087aa7675af21b8", "village": "ae56dd41aced49d055e3fe2fb2d43df8c336cf25fc26902beb167ff9977c7597",
			"maze": "93eb2142508f39987013fecd38052bb20ba1385af630e9263ed66c45f5f087bb", "cave": "d498209549ca93844718ebab0cf3f940a99ca03e96764bd83ba258b0a9ee84b4",
			"lightspire": "05838bfb6f40d94096ca3110f3234c76ed49348dae20bf9f0c7710c321962baf",
			"storm": "565ae455444a81a98dead9902b896f09e5eef3af32800429b3efe509e6d527f7"},
	},
	16: {  # (version 15 with Bellhaven under the sea: test_bellhaven.gd)
		"heights": {12345: [28, 24, 17, 31, 28], 777: [28, 26, 20, 27, 16]},
		"blocks": {12345: "2b86223f885c224c4b204b047ae8a7b6506cea504bbb296cd9e5b355ec4b4018",
			777: "6bbcd0f84e5df3254a18b5a76999622ed454980594d68097f0dd4ef01c0e14b1"},
		"grove_blocks": {12345: "a68da226ae258404544946da46338ba5f41ab05468efd56d20b85fee7140d610",
			777: "4494330432ce5f054a01f8445063701b34fe7cfe97cb3a5a6b647240b40b41e8"},
		"places": {"ruinwood": "d392dfd388c5b295c5c9970e1a0697dc5cc03c4a209f37098398aa67f69b74fb",
			"highlands": "9662c487d4ad8d0b85b062ff44f8163d4a03118e3bdfd4105407a34fff2ea0e9",
			"shore": "8e1af641ba604a31c3d0b8ba00b1dfc478caaab5863b3b6e1716fee0338f1e60",
			"island": "860cbd000a66f71d3c6cece7ab4cb7352811827615c1957a7d3355125478b66c",
			"lighthouse": "19f6367d5743eb52398d5634baa612ee719984e36df64de924fae1d2f5c383be",
			"grotto": "4ac3aa841de20e4ac8a792a681307be002ef1e63ff556d5e0087aa7675af21b8", "village": "ae56dd41aced49d055e3fe2fb2d43df8c336cf25fc26902beb167ff9977c7597",
			"maze": "93eb2142508f39987013fecd38052bb20ba1385af630e9263ed66c45f5f087bb", "cave": "d498209549ca93844718ebab0cf3f940a99ca03e96764bd83ba258b0a9ee84b4",
			"lightspire": "05838bfb6f40d94096ca3110f3234c76ed49348dae20bf9f0c7710c321962baf",
			"storm": "565ae455444a81a98dead9902b896f09e5eef3af32800429b3efe509e6d527f7",
			"bellhaven": "fe9abac68664d8bf6df0a6f4135124790ef47770906f16412e9855ed1114dddb"},
	},
	17: {  # (version 16 with Hoarfell in the sea: test_hoarfell.gd)
		"heights": {12345: [28, 24, 17, 31, 28], 777: [28, 26, 20, 27, 16]},
		"blocks": {12345: "2b86223f885c224c4b204b047ae8a7b6506cea504bbb296cd9e5b355ec4b4018",
			777: "6bbcd0f84e5df3254a18b5a76999622ed454980594d68097f0dd4ef01c0e14b1"},
		"grove_blocks": {12345: "a68da226ae258404544946da46338ba5f41ab05468efd56d20b85fee7140d610",
			777: "4494330432ce5f054a01f8445063701b34fe7cfe97cb3a5a6b647240b40b41e8"},
		"places": {"ruinwood": "d392dfd388c5b295c5c9970e1a0697dc5cc03c4a209f37098398aa67f69b74fb",
			"highlands": "9662c487d4ad8d0b85b062ff44f8163d4a03118e3bdfd4105407a34fff2ea0e9",
			"shore": "8e1af641ba604a31c3d0b8ba00b1dfc478caaab5863b3b6e1716fee0338f1e60",
			"island": "860cbd000a66f71d3c6cece7ab4cb7352811827615c1957a7d3355125478b66c",
			"lighthouse": "19f6367d5743eb52398d5634baa612ee719984e36df64de924fae1d2f5c383be",
			"grotto": "4ac3aa841de20e4ac8a792a681307be002ef1e63ff556d5e0087aa7675af21b8", "village": "ae56dd41aced49d055e3fe2fb2d43df8c336cf25fc26902beb167ff9977c7597",
			"maze": "93eb2142508f39987013fecd38052bb20ba1385af630e9263ed66c45f5f087bb", "cave": "d498209549ca93844718ebab0cf3f940a99ca03e96764bd83ba258b0a9ee84b4",
			"lightspire": "05838bfb6f40d94096ca3110f3234c76ed49348dae20bf9f0c7710c321962baf",
			"storm": "565ae455444a81a98dead9902b896f09e5eef3af32800429b3efe509e6d527f7",
			"bellhaven": "fe9abac68664d8bf6df0a6f4135124790ef47770906f16412e9855ed1114dddb",
			"hoarfell": "5285069b65bc9a5b7ffd317a1c72264977b657e7d3fa4f23a10e8ff0dc1877b3"},
	},
	18: {  # (version 17 with Sandhallow in the sea: test_sandhallow.gd)
		"heights": {12345: [28, 24, 17, 31, 28], 777: [28, 26, 20, 27, 16]},
		"blocks": {12345: "2b86223f885c224c4b204b047ae8a7b6506cea504bbb296cd9e5b355ec4b4018",
			777: "6bbcd0f84e5df3254a18b5a76999622ed454980594d68097f0dd4ef01c0e14b1"},
		"grove_blocks": {12345: "a68da226ae258404544946da46338ba5f41ab05468efd56d20b85fee7140d610",
			777: "4494330432ce5f054a01f8445063701b34fe7cfe97cb3a5a6b647240b40b41e8"},
		"places": {"ruinwood": "d392dfd388c5b295c5c9970e1a0697dc5cc03c4a209f37098398aa67f69b74fb",
			"highlands": "9662c487d4ad8d0b85b062ff44f8163d4a03118e3bdfd4105407a34fff2ea0e9",
			"shore": "8e1af641ba604a31c3d0b8ba00b1dfc478caaab5863b3b6e1716fee0338f1e60",
			"island": "860cbd000a66f71d3c6cece7ab4cb7352811827615c1957a7d3355125478b66c",
			"lighthouse": "19f6367d5743eb52398d5634baa612ee719984e36df64de924fae1d2f5c383be",
			"grotto": "4ac3aa841de20e4ac8a792a681307be002ef1e63ff556d5e0087aa7675af21b8", "village": "ae56dd41aced49d055e3fe2fb2d43df8c336cf25fc26902beb167ff9977c7597",
			"maze": "93eb2142508f39987013fecd38052bb20ba1385af630e9263ed66c45f5f087bb", "cave": "d498209549ca93844718ebab0cf3f940a99ca03e96764bd83ba258b0a9ee84b4",
			"lightspire": "05838bfb6f40d94096ca3110f3234c76ed49348dae20bf9f0c7710c321962baf",
			"storm": "565ae455444a81a98dead9902b896f09e5eef3af32800429b3efe509e6d527f7",
			"bellhaven": "fe9abac68664d8bf6df0a6f4135124790ef47770906f16412e9855ed1114dddb",
			"hoarfell": "5285069b65bc9a5b7ffd317a1c72264977b657e7d3fa4f23a10e8ff0dc1877b3",
			"sandhallow": "200165f87ea22be839316dbf1dcf966f5b9e16285d139b10b48c21b8f1a7ba78"},
	},
	19: {  # (version 18 with Underhaven below it and the ways down: test_underhaven.gd)
		"heights": {12345: [28, 24, 17, 31, 28], 777: [28, 26, 20, 27, 16]},
		"blocks": {12345: "2b86223f885c224c4b204b047ae8a7b6506cea504bbb296cd9e5b355ec4b4018",
			777: "6bbcd0f84e5df3254a18b5a76999622ed454980594d68097f0dd4ef01c0e14b1"},
		"grove_blocks": {12345: "a68da226ae258404544946da46338ba5f41ab05468efd56d20b85fee7140d610",
			777: "4494330432ce5f054a01f8445063701b34fe7cfe97cb3a5a6b647240b40b41e8"},
		"places": {"ruinwood": "d392dfd388c5b295c5c9970e1a0697dc5cc03c4a209f37098398aa67f69b74fb",
			"highlands": "9662c487d4ad8d0b85b062ff44f8163d4a03118e3bdfd4105407a34fff2ea0e9",
			"shore": "8e1af641ba604a31c3d0b8ba00b1dfc478caaab5863b3b6e1716fee0338f1e60",
			"island": "860cbd000a66f71d3c6cece7ab4cb7352811827615c1957a7d3355125478b66c",
			"lighthouse": "19f6367d5743eb52398d5634baa612ee719984e36df64de924fae1d2f5c383be",
			"grotto": "4ac3aa841de20e4ac8a792a681307be002ef1e63ff556d5e0087aa7675af21b8", "village": "ae56dd41aced49d055e3fe2fb2d43df8c336cf25fc26902beb167ff9977c7597",
			"maze": "93eb2142508f39987013fecd38052bb20ba1385af630e9263ed66c45f5f087bb", "cave": "d498209549ca93844718ebab0cf3f940a99ca03e96764bd83ba258b0a9ee84b4",
			"lightspire": "05838bfb6f40d94096ca3110f3234c76ed49348dae20bf9f0c7710c321962baf",
			"storm": "565ae455444a81a98dead9902b896f09e5eef3af32800429b3efe509e6d527f7",
			"bellhaven": "fe9abac68664d8bf6df0a6f4135124790ef47770906f16412e9855ed1114dddb",
			"hoarfell": "5285069b65bc9a5b7ffd317a1c72264977b657e7d3fa4f23a10e8ff0dc1877b3",
			"sandhallow": "200165f87ea22be839316dbf1dcf966f5b9e16285d139b10b48c21b8f1a7ba78",
			"way": "0ba0545dd0970957dc93572179fcd62636f05a7a8b6700309d70413bd7776c9f"},
	},
	20: {  # (version 19, but for the countries of Underhaven: test_golden_blocks_of_underhaven)
		"heights": {12345: [28, 24, 17, 31, 28], 777: [28, 26, 20, 27, 16]},
		"blocks": {12345: "2b86223f885c224c4b204b047ae8a7b6506cea504bbb296cd9e5b355ec4b4018",
			777: "6bbcd0f84e5df3254a18b5a76999622ed454980594d68097f0dd4ef01c0e14b1"},
		"grove_blocks": {12345: "a68da226ae258404544946da46338ba5f41ab05468efd56d20b85fee7140d610",
			777: "4494330432ce5f054a01f8445063701b34fe7cfe97cb3a5a6b647240b40b41e8"},
		"places": {"ruinwood": "d392dfd388c5b295c5c9970e1a0697dc5cc03c4a209f37098398aa67f69b74fb",
			"highlands": "9662c487d4ad8d0b85b062ff44f8163d4a03118e3bdfd4105407a34fff2ea0e9",
			"shore": "8e1af641ba604a31c3d0b8ba00b1dfc478caaab5863b3b6e1716fee0338f1e60",
			"island": "860cbd000a66f71d3c6cece7ab4cb7352811827615c1957a7d3355125478b66c",
			"lighthouse": "19f6367d5743eb52398d5634baa612ee719984e36df64de924fae1d2f5c383be",
			"grotto": "4ac3aa841de20e4ac8a792a681307be002ef1e63ff556d5e0087aa7675af21b8", "village": "ae56dd41aced49d055e3fe2fb2d43df8c336cf25fc26902beb167ff9977c7597",
			"maze": "93eb2142508f39987013fecd38052bb20ba1385af630e9263ed66c45f5f087bb", "cave": "d498209549ca93844718ebab0cf3f940a99ca03e96764bd83ba258b0a9ee84b4",
			"lightspire": "05838bfb6f40d94096ca3110f3234c76ed49348dae20bf9f0c7710c321962baf",
			"storm": "565ae455444a81a98dead9902b896f09e5eef3af32800429b3efe509e6d527f7",
			"bellhaven": "fe9abac68664d8bf6df0a6f4135124790ef47770906f16412e9855ed1114dddb",
			"hoarfell": "5285069b65bc9a5b7ffd317a1c72264977b657e7d3fa4f23a10e8ff0dc1877b3",
			"sandhallow": "200165f87ea22be839316dbf1dcf966f5b9e16285d139b10b48c21b8f1a7ba78",
			"way": "0ba0545dd0970957dc93572179fcd62636f05a7a8b6700309d70413bd7776c9f"},
	},
}


func test_golden_heights_and_blocks_for_every_version() -> void:
	assert_eq(GOLDEN.keys().size(), TerrainGenerator.VERSION - TerrainGenerator.OLDEST_SUPPORTED + 1,
		"golden values for every supported version")
	var before := TerrainGenerator.version
	for v: int in GOLDEN:
		assert_true(TerrainGenerator.use_version(v), "version %d is supported" % v)
		for world_seed: int in GOLDEN[v].heights:
			var got: Array = []
			for p in SAMPLE_POINTS:
				got.append(TerrainGenerator.height_at(world_seed, p[0], p[1]))
			assert_eq(got, GOLDEN[v].heights[world_seed], "v%d heights, seed %d" % [v, world_seed])
		for world_seed: int in GOLDEN[v].blocks:
			assert_eq(_fingerprint(world_seed), GOLDEN[v].blocks[world_seed], "v%d blocks, seed %d" % [v, world_seed])
		for world_seed: int in GOLDEN[v].get("grove_blocks", {}):
			var c := Vector2i(TerrainGenerator.first_grove_center(world_seed).round())
			assert_eq(_fingerprint(world_seed, c), GOLDEN[v].grove_blocks[world_seed], "v%d grove blocks, seed %d" % [v, world_seed])
		for place: String in GOLDEN[v].get("places", {}):
			assert_eq(_fingerprint(12345, _place(place)), GOLDEN[v].places[place], "v%d blocks, seed 12345 at the first %s" % [v, place])
	TerrainGenerator.version = before


## The middle of a place every version 6 world has, for seed 12345.
func _place(id: String) -> Vector2i:
	match id:
		"ruinwood":
			return Vector2i(TerrainGenerator.first_ruinwood_center(12345).round())
		"highlands":
			return Vector2i(TerrainGenerator.first_highlands_center(12345).round())
		"shore":
			var sea := TerrainGenerator.first_sea_center(12345)
			return Vector2i((sea - sea.normalized() * TerrainGenerator.FIRST_SEA_RADIUS).round())
		"lighthouse":
			var l := StructurePlacer.first_lighthouse(12345)
			return Vector2i(l.x, l.z)
		"grotto":
			return Grottoes.first(12345).center
		"maze":
			TerrainGenerator.use_version(10)
			return Mazes.near(12345, Vector2.ZERO, 1500.0)[0].center
		"cave":
			TerrainGenerator.use_version(11)
			var c: Vector3i = Caves.near(12345, Vector2.ZERO, 1500.0)[0].mouth
			return Vector2i(c.x, c.z)
		"lightspire":
			TerrainGenerator.use_version(14)  # (a maze or a cave before it leaves an older one)
			Lightspire.light([])
			return Vector2i(Lightspire.center(12345).round())
		"storm":
			TerrainGenerator.use_version(15)
			return Vector2i(StormIsles.isles(12345)[StormIsles.LANDING].at)
		"bellhaven":
			TerrainGenerator.use_version(16)
			return Bellhaven.middle(12345)
		"hoarfell":
			TerrainGenerator.use_version(17)
			return Hoarfell.middle(12345)
		"sandhallow":
			TerrainGenerator.use_version(18)
			return Sandhallow.middle(12345)
		"way":
			TerrainGenerator.use_version(19)
			DeepWays.close([])
			return DeepWays.near(12345, Vector2.ZERO, 520.0)[0].center
		"village":
			return Villages.near(12345, Vector2.ZERO, 900.0)[0].center
	var island := SkyIslands.first(12345)
	return Vector2i(island.center)


## A hash of the blocks in a wide sample of columns around the spawn (trees, flowers and the tower
## included), from two below the ground to the top of each column.
## A hash of every column top (from 2 below the ground up) in a 145 x 145 square around `center`, every
## third column.
func _fingerprint(world_seed: int, center := Vector2i.ZERO) -> String:
	var parts := PackedStringArray()
	for x in range(center.x - 72, center.x + 73, 3):
		for z in range(center.y - 72, center.y + 73, 3):
			var col := TerrainGenerator.column_at(world_seed, x, z)
			var ids := PackedStringArray()
			for y in range(int(col.h) - 2, int(col.top) + 1):
				ids.append(str(TerrainGenerator.block_in_column(col, x, y, z)))
			parts.append("%d,%d:%d:%s" % [x, z, int(col.h), ",".join(ids)])
	return ";".join(parts).sha256_text()


## S28-1: and far below it.
func test_golden_blocks_of_underhaven() -> void:
	var before := TerrainGenerator.version
	DeepWays.close([])
	DeepLands.keep(null)
	for one: Array in [[19, "0845372b2f7b05e850ecf241c1fe4b0b74d31523a57b4aaff51e58cf4f688fb5"], [20, "d3ec4dc3b548dddff43d670bfb4ca41b40cc0ff2ad9245a3d6b0ed47bf878761"]]:
		TerrainGenerator.use_version(one[0])
		var parts := PackedStringArray()
		for x in range(-96, 97, 12):
			for z in range(-296, -103, 12):
				for y in range(-318, -65, 7):
					parts.append(str(TerrainGenerator.block_at(12345, x, y, z)))
		assert_eq(",".join(parts).sha256_text(), one[1], "version %d" % one[0])
	TerrainGenerator.version = before


func test_only_supported_versions_can_be_used() -> void:
	var before := TerrainGenerator.version
	for bad in [TerrainGenerator.OLDEST_SUPPORTED - 1, TerrainGenerator.VERSION + 1, 0, -3]:
		assert_false(TerrainGenerator.supports(bad), "v%d" % bad)
	assert_false(TerrainGenerator.supports("3"), "only ints")
	assert_true(TerrainGenerator.supports(TerrainGenerator.VERSION))
	assert_false(TerrainGenerator.use_version(TerrainGenerator.VERSION + 1), "refused")
	assert_eq(TerrainGenerator.version, before, "nothing changed")


func test_same_seed_same_world_different_seed_different_world() -> void:
	var same := true
	var differs := false
	for x in range(-50, 50, 7):
		for z in range(-50, 50, 7):
			if TerrainGenerator.height_at(1, x, z) != TerrainGenerator.height_at(1, x, z):
				same = false
			if TerrainGenerator.height_at(1, x, z) != TerrainGenerator.height_at(2, x, z):
				differs = true
	assert_true(same)
	assert_true(differs)


func test_column_structure() -> void:
	for p in SAMPLE_POINTS:
		var h := TerrainGenerator.height_at(12345, p[0], p[1])
		if h <= TerrainGenerator.SEA_LEVEL:
			continue  # v6: under the sea (test_coast.gd)
		var above := TerrainGenerator.block_at(12345, p[0], h + 1, p[1])
		assert_true(above == TerrainGenerator.AIR or above in BlockLibrary.PLANTS or above in TREE_PARTS,
			"only air, a plant or a tree on the ground")
		var ground := TerrainGenerator.block_at(12345, p[0], h, p[1])
		assert_eq(ground, TerrainGenerator.MOSS if TerrainGenerator.is_grove(12345, p[0], p[1]) and ground != TerrainGenerator.GRASS else TerrainGenerator.GRASS)
		assert_eq(TerrainGenerator.block_at(12345, p[0], h - 1, p[1]), TerrainGenerator.DIRT)
		assert_eq(TerrainGenerator.block_at(12345, p[0], h - 4, p[1]), TerrainGenerator.STONE)


func test_heights_stay_inside_world_limits_and_are_walkable() -> void:
	var log := WorldEditLog.new()
	for x in range(-2000, 2000, 97):
		for z in range(-2000, 2000, 89):
			var h := TerrainGenerator.height_at(31337, x, z)
			assert_true(h > log.min_y + 8 and h < log.max_y - 32, "height %d at %d,%d" % [h, x, z])
	# Gentle slopes: neighbouring columns never differ by more than 3 blocks.
	for x in range(-200, 200, 5):
		var a := TerrainGenerator.height_at(31337, x, 0)
		var b := TerrainGenerator.height_at(31337, x + 1, 0)
		assert_true(absi(a - b) <= 3, "cliff at x=%d (%d -> %d)" % [x, a, b])


func test_negative_and_huge_seeds_do_not_crash_and_are_stable() -> void:
	for s in [-1, 0, 9007199254740993, -9007199254740993]:
		assert_eq(TerrainGenerator.height_at(s, 10, 10), TerrainGenerator.height_at(s, 10, 10))


func test_terrain_getter_integration_with_edit_log() -> void:
	var log := WorldEditLog.new(12345)
	log.terrain_getter = func(pos: Vector3i): return TerrainGenerator.block_at(12345, pos.x, pos.y, pos.z)
	var h := TerrainGenerator.height_at(12345, 0, 0)
	assert_eq(log.request_edit(1, Vector3i(0, h + 3, 0), TerrainGenerator.AIR).get("error"), "no_change", "breaking air")
	assert_eq(log.request_edit(1, Vector3i(0, h, 0), TerrainGenerator.GRASS).get("error"), "no_change", "placing existing grass")
	assert_true(log.request_edit(1, Vector3i(0, h, 0), TerrainGenerator.AIR)["ok"], "digging the surface is a real edit")
	assert_true(log.request_edit(1, Vector3i(0, h + 1, 0), 4)["ok"], "building on air is a real edit")


## Voxel Tools generates on worker threads while the main thread may add a new seed. Many threads
## creating and reading seeds at once must not crash and must still give the same heights.
## (Threads share no arrays: Godot Arrays are not safe to read from several threads at once.)
func test_concurrent_seeds_are_safe_and_unchanged() -> void:
	# Version 4: every new seed in version 5 also plans its paths (S4-9), far too slow for 1,900 seeds,
	# and the noise cache this checks is the same. test_paths.gd checks the path cache under threads.
	TerrainGenerator.use_version(4)
	var expected := PackedInt32Array()
	for i in 200:
		expected.append(TerrainGenerator.height_at(12345, i * 7, -i * 3))
	var threads: Array[Thread] = []
	for t in 8:
		var thread := Thread.new()
		thread.start(_heights_while_adding_seeds.bind(t))
		threads.append(thread)
	for i in 300:
		TerrainGenerator.height_at(700000 + i, 0, 0)  # main thread adds seeds too
	for t in 8:
		var got: PackedInt32Array = threads[t].wait_to_finish()
		assert_eq(got, expected, "thread %d" % t)
	TerrainGenerator.use_version(TerrainGenerator.VERSION)


func _heights_while_adding_seeds(t: int) -> PackedInt32Array:
	var heights := PackedInt32Array()
	for i in 200:
		TerrainGenerator.height_at(900000 + t * 1000 + i, i, -i)  # a new seed every call
		heights.append(TerrainGenerator.height_at(12345, i * 7, -i * 3))
	return heights


# --- Sunlit Meadows (terrain v2): trees, flowers, the spawn clearing --------------------------

const MM := preload("res://scripts/autoload/multiplayer_manager.gd")


func test_terrain_version_is_part_of_the_join_protocol() -> void:
	assert_eq(MM.TERRAIN_VERSION, TerrainGenerator.VERSION,
		"terrain changed: set MultiplayerManager.TERRAIN_VERSION and bump PROTOCOL_VERSION")


func test_golden_tree() -> void:
	# Pins tree placement (the hash and the grove noise) like the golden heights pin the ground.
	_in_version(3, func() -> void:
		assert_eq(TerrainGenerator.tree_in_cell(12345, -8, -7), {"x": -60, "z": -51, "base": 24, "height": 5}))
	_in_version(4, func() -> void:
		assert_eq(TerrainGenerator.tree_in_cell(12345, -8, -7),
			{"x": -61, "z": -52, "base": 24, "height": 4, "kind": "oak", "radius": 2}, "v4"))


func test_v3_trees_stand_on_the_ground_inside_their_square() -> void:
	_in_version(3, _check_v3_trees)


func _check_v3_trees() -> void:
	var cell := TerrainGenerator.TREE_CELL
	var found := 0
	for cx in range(-10, 10):
		for cz in range(-10, 10):
			var t := TerrainGenerator.tree_in_cell(12345, cx, cz)
			if t.is_empty():
				continue
			found += 1
			assert_eq(t, TerrainGenerator.tree_in_cell(12345, cx, cz), "deterministic")
			assert_eq(t.base, TerrainGenerator.height_at(12345, t.x, t.z) + 1, "trunk starts on the ground")
			# The crown reaches 2 blocks from the trunk: it must stay inside the tree's own square.
			assert_true(t.x - 2 >= cx * cell and t.x + 2 < (cx + 1) * cell, "crown inside square x")
			assert_true(t.z - 2 >= cz * cell and t.z + 2 < (cz + 1) * cell, "crown inside square z")
			assert_true(t.height >= TerrainGenerator.TREE_MIN_HEIGHT and t.height <= TerrainGenerator.TREE_MAX_HEIGHT)
			for y in range(t.base, t.base + t.height):
				assert_eq(TerrainGenerator.block_at(12345, t.x, y, t.z), TerrainGenerator.LOG)
			assert_eq(TerrainGenerator.block_at(12345, t.x, t.base + t.height, t.z), TerrainGenerator.LEAVES, "crown on top")
	assert_true(found > 20 and found < 250, "a meadow with groves, not bare or a forest (%d trees)" % found)


func test_players_start_in_a_clearing() -> void:
	for x in range(-8, 9):
		for z in range(-8, 9):
			var col := TerrainGenerator.column_at(12345, x, z)
			for y in range(int(col.h) + 1, int(col.h) + 10):
				var b := TerrainGenerator.block_in_column(col, x, y, z)
				assert_true(b == TerrainGenerator.AIR or b in BlockLibrary.PLANTS, "no tree at %d,%d,%d" % [x, y, z])


func test_flowers_grow_only_on_grass() -> void:
	var flowers := 0
	for x in range(-40, 40):
		for z in range(-40, 40):
			var col := TerrainGenerator.column_at(12345, x, z)
			if not col.flower:
				continue
			var b := TerrainGenerator.block_in_column(col, x, int(col.h) + 1, z)
			if b == TerrainGenerator.FLOWER:
				flowers += 1
				assert_eq(TerrainGenerator.block_in_column(col, x, int(col.h), z), TerrainGenerator.GRASS)
	assert_true(flowers > 50, "patches of wildflowers (%d)" % flowers)


func test_column_top_covers_every_block() -> void:
	# SeedVoxelGenerator only generates up to `top`: anything above it would be lost.
	for x in range(-70, -40):
		for z in range(-60, -40):
			var col := TerrainGenerator.column_at(12345, x, z)
			for y in range(int(col.top) + 1, int(col.top) + 12):
				assert_eq(TerrainGenerator.block_in_column(col, x, y, z), TerrainGenerator.AIR, "above top at %d,%d,%d" % [x, y, z])
			assert_true(int(col.top) >= int(col.h))


# --- Version 4: biomes and tree kinds ---------------------------------------------------------------

const TREE_PARTS := [TerrainGenerator.LOG, TerrainGenerator.LEAVES, TerrainGenerator.BIRCH_LOG,
	TerrainGenerator.BIRCH_LEAVES, TerrainGenerator.PINE_LOG, TerrainGenerator.PINE_NEEDLES,
	TerrainGenerator.ELDER_LOG, TerrainGenerator.ELDER_LEAVES]


## Runs `check` with terrain version `v`, then puts the newest version back.
func _in_version(v: int, check: Callable) -> void:
	var before := TerrainGenerator.version
	TerrainGenerator.use_version(v)
	check.call()
	TerrainGenerator.use_version(before)


func test_v3_worlds_have_no_grove() -> void:
	_in_version(3, func() -> void:
		var c := TerrainGenerator.first_grove_center(12345)
		assert_eq(TerrainGenerator.grove_weight(12345, int(c.x), int(c.y)), 0.0)
		assert_true(TerrainGenerator.giant_in_cell(12345, 0, 0).is_empty()))


func test_players_start_in_the_meadow_and_a_grove_is_a_short_walk_away() -> void:
	for world_seed in [12345, 777, 1, 2, 3, -99, 424242, 9000001]:
		for x in range(-80, 81, 4):
			for z in range(-80, 81, 4):
				if Vector2(x, z).length() <= TerrainGenerator.SPAWN_MEADOW_RADIUS:
					assert_false(TerrainGenerator.is_grove(world_seed, x, z), "spawn meadow, seed %d" % world_seed)
		var c := TerrainGenerator.first_grove_center(world_seed)
		assert_true(TerrainGenerator.is_grove(world_seed, int(c.x), int(c.y)), "the first grove, seed %d" % world_seed)
		assert_true(c.length() < 200.0, "within a couple of minutes' walk")


func test_v4_trees_come_in_kinds_and_heights_and_stay_in_their_square() -> void:
	var cell := TerrainGenerator.TREE_CELL
	var kinds := {}
	var heights := {}
	for cx in range(-40, 40):
		for cz in range(-40, 40):
			var t := TerrainGenerator.tree_in_cell(12345, cx, cz)
			if t.is_empty() or t.kind == "bent" or DeepWays.occupied(12345, t.x, t.z):  # Highland pines: test_highlands.gd; S28-1: none over a way down
				continue
			kinds[t.kind] = kinds.get(t.kind, 0) + 1
			heights[t.height] = true
			var r: int = t.radius
			assert_true(t.x - r >= cx * cell and t.x + r < (cx + 1) * cell, "crown inside square x")
			assert_true(t.z - r >= cz * cell and t.z + r < (cz + 1) * cell, "crown inside square z")
			assert_eq(t.base, TerrainGenerator.height_at(12345, t.x, t.z) + 1, "trunk starts on the ground")
			var parts: Array = TerrainGenerator.TREE_BLOCKS[t.kind]
			for y in range(t.base, t.base + t.height):
				assert_eq(TerrainGenerator.block_at(12345, t.x, y, t.z), parts[0], "%s trunk" % t.kind)
			assert_eq(TerrainGenerator.block_at(12345, t.x, t.base + t.height, t.z), parts[1], "%s crown on top" % t.kind)
			if t.kind == "elder":
				assert_true(TerrainGenerator.is_grove(12345, t.x, t.z) or TerrainGenerator.grove_weight(12345, t.x, t.z) > 0.3 \
					or TerrainGenerator.ruinwood_weight(12345, t.x, t.z) > 0.3, "young elderwood grows in the grove and Ruinwood")
			if t.kind == "pine":
				assert_true(TerrainGenerator.height_at(12345, t.x, t.z) >= TerrainGenerator.BASE_HEIGHT + TerrainGenerator.PINE_HILL,
					"pines on the hills")
	for kind in ["oak", "birch", "pine", "elder"]:
		assert_true(kinds.get(kind, 0) > 0, "some %s trees (%s)" % [kind, kinds])
	assert_true(heights.size() >= 6, "many tree heights (%s)" % heights.keys())


func test_giant_elderwoods_stand_in_the_grove_on_two_by_two_trunks() -> void:
	var found := 0
	for gx in range(-15, 15):
		for gz in range(-15, 15):
			var g := TerrainGenerator.giant_in_cell(12345, gx, gz)
			if g.is_empty():
				continue
			found += 1
			assert_true(TerrainGenerator.is_grove(12345, g.x, g.z) or TerrainGenerator.ruinwood_weight(12345, g.x, g.z) > 0.5,
				"giants grow only in the grove and Ruinwood")
			assert_true(g.height >= 9 and g.height <= 13)
			for dx in 2:
				for dz in 2:
					var x: int = g.x + dx
					var z: int = g.z + dz
					assert_true(TerrainGenerator.height_at(12345, x, z) + 1 >= g.base, "no gap under the trunk")
					var top: int = g.base + g.height - 1
					assert_eq(TerrainGenerator.block_at(12345, x, top, z), TerrainGenerator.ELDER_LOG, "2 x 2 trunk")
			assert_eq(TerrainGenerator.block_at(12345, g.x, g.base + g.height + 1, g.z), TerrainGenerator.ELDER_LEAVES, "crown")
	assert_true(found >= 5, "giant trees in the grove (%d)" % found)


func test_grove_ground_is_moss_with_ferns_and_glowcaps() -> void:
	var c := TerrainGenerator.first_grove_center(12345)
	var counts := {}
	for x in range(int(c.x) - 20, int(c.x) + 20):
		for z in range(int(c.y) - 20, int(c.y) + 20):
			var col := TerrainGenerator.column_at(12345, x, z)
			var h: int = col.h
			var ground := TerrainGenerator.block_in_column(col, x, h, z)
			var above := TerrainGenerator.block_in_column(col, x, h + 1, z)
			counts[ground] = counts.get(ground, 0) + 1
			if above in [TerrainGenerator.FERN, TerrainGenerator.GLOWCAP]:
				counts[above] = counts.get(above, 0) + 1
				assert_eq(ground, TerrainGenerator.MOSS, "grove plants grow on moss")
			assert_true(above != TerrainGenerator.FLOWER, "no meadow flowers in the deep grove")
	assert_true(counts.get(TerrainGenerator.MOSS, 0) > 1200, "mostly moss (%s)" % counts)
	assert_true(counts.get(TerrainGenerator.FERN, 0) > 40, "ferns (%s)" % counts)
	assert_true(counts.get(TerrainGenerator.GLOWCAP, 0) > 5, "glowcaps (%s)" % counts)


func test_v4_column_top_covers_every_block_in_the_grove() -> void:
	# Giant crowns reach out of their trunk's column: every column under one must know its top.
	var c := TerrainGenerator.first_grove_center(12345)
	for x in range(int(c.x) - 24, int(c.x) + 24):
		for z in range(int(c.y) - 24, int(c.y) + 24):
			var col := TerrainGenerator.column_at(12345, x, z)
			for y in range(int(col.top) + 1, int(col.top) + 8):
				assert_eq(TerrainGenerator.block_in_column(col, x, y, z), TerrainGenerator.AIR, "above top at %d,%d,%d" % [x, y, z])
