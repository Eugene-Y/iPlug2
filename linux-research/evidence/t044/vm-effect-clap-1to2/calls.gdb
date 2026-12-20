set pagination off
set breakpoint pending on
handle SIGPIPE nostop noprint
break 'iplug::IPlugCLAP::guiSetScale(double)'
commands
silent
python gdb.write("%.3f " % __import__("time").time())
printf "clap set_scale %g\n", $d0
continue
end
break 'iplug::IPlugCLAP::guiSetSize(unsigned int, unsigned int)'
commands
silent
python gdb.write("%.3f " % __import__("time").time())
printf "clap set_size %d x %d\n", $w1, $w2
continue
end
break 'iplug::IPlugCLAP::guiShow()'
commands
silent
python gdb.write("%.3f " % __import__("time").time())
printf "clap show\n"
continue
end
break 'iplug::IPlugCLAP::guiDestroy()'
commands
silent
python gdb.write("%.3f " % __import__("time").time())
printf "clap destroy\n"
continue
end
break iplug::igraphics::IGEditorDelegate::UpdateEditorSizeForScreenScale
commands
silent
python gdb.write("%.3f " % __import__("time").time())
printf "UpdateEditorSizeForScreenScale (CLAP gui.create / VST3 createView)\n"
continue
end
break iplug::igraphics::IGEditorDelegate::SetScreenScale
commands
silent
python gdb.write("%.3f " % __import__("time").time())
printf "host scale (IGEditorDelegate::SetScreenScale) %g\n", $s0
continue
end
break iplug::igraphics::IGEditorDelegate::OnParentWindowResize
commands
silent
python gdb.write("%.3f " % __import__("time").time())
printf "host resize (OnParentWindowResize) %d x %d\n", $w1, $w2
continue
end
break iplug::IPlugAPIBase::EditorResizeFromUI
commands
silent
python gdb.write("%.3f " % __import__("time").time())
printf "EditorResizeFromUI %d x %d, needsPlatformResize %d\n", $w1, $w2, $w3
continue
end
break iplug::igraphics::linux_scale::QueryDesktopScale
commands
silent
python gdb.write("%.3f " % __import__("time").time())
printf "QueryDesktopScale\n"
continue
end
break iplug::igraphics::IGraphics::SetScreenScale
commands
silent
python gdb.write("%.3f " % __import__("time").time())
printf "IGraphics::SetScreenScale %g\n", $s0
continue
end
break iplug::igraphics::IGraphicsLinux::HandleConfigure
commands
silent
python gdb.write("%.3f " % __import__("time").time())
printf "ConfigureNotify window 0x%lx %d x %d\n", *(unsigned long*)($x1+40), *(int*)($x1+56), *(int*)($x1+60)
continue
end
continue
