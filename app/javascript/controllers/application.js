import { Application } from "@hotwired/stimulus";
import TomSelect from "@umts/stimulus/tom-select";
import Clipboard from "@umts/stimulus/clipboard";
import Popover from "@umts/stimulus/popover";
import Template from "@umts/stimulus/template";
import Remove from "@umts/stimulus/remove";

const application = Application.start();
application.register("clipboard", Clipboard);
application.register("popover", Popover);
application.register("remove", Remove);
application.register("template", Template);
application.register("tom-select", TomSelect);

// Configure Stimulus development experience
application.debug = false;
window.Stimulus = application;

export { application };
