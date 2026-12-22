from PyInstaller.utils.hooks import collect_data_files, copy_metadata

datas = copy_metadata("ciphwren_dav")
datas += collect_data_files("ciphwren_dav")
